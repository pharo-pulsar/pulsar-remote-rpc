"
Opens a loopback-only TCP endpoint that makes this image the owning side of a Pulsar RPC session: another Pharo image — typically a Pulsar development image or a script — connects through PRCConnection and works on the objects that live here via proxies. It is the entry point for the remote browsing, debugging and test-running tools that live on the far end of the wire.

Each accepted socket becomes an independent PRCConnection session with its own export table, reference lifetimes and dispatcher view; sessions never share published objects, and closing one releases only its own. The server is the admission policy: it caps how many sessions it keeps (16 by default), refuses excess connections before the handshake, and a failing handshake never takes down the listener; handler capacity for later sessions can be tuned per session. Stopping the server stops accepting and closes every session, which clears their export registries and pending requests.

The core services — the object proxy protocol, collection paging and block invocation — are installed automatically on every session. The richer catalog, test-execution and debugger services are opt-in on the server's dispatcher, before or after starting; the class- and method-change mirrors (PRCClassChangeService, PRCMethodChangeService) install themselves with the core services, one per dispatcher, and say nothing until a peer sends Classes.subscribe or Methods.subscribe; each end may also register handlers of its own for requests that travel in the reverse direction.

```smalltalk
""Target image: publish the endpoint (port 0 lets the system pick one)""
server := PRCServer new startOnPort: 9000.

""Client image: work on the target through proxies""
remote := PRCConnection connectTo: '127.0.0.1' port: 9000 dispatcher: PRCDispatcher new.

""Target image: disconnect everyone""
server stop.
```

See `PRCConnection` for the per-session mechanics and the client side, `PRCDispatcher` for the handler registry, and `PRCRemoteObject` for what the connecting image actually sees. Optional services: `PRCClassCatalogService`, `PRCMethodCatalogService`, `PRCMethodChangeService`, `PRCTestService`, `PRCDebugService`. Stopping me stops accepting, closes the sessions I am still tracking, ends the accept loop and retires the announcement mirrors my dispatcher was running for them.
"
Class {
	#name : 'PRCServer',
	#superclass : 'Object',
	#instVars : [
		'socket',
		'dispatcher',
		'sessions',
		'lock',
		'process',
		'running',
		'handlerLimits',
		'maxSessions',
		'acceptedCount'
	],
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'lifecycle' }
PRCServer >> acceptLoop [
	"Accept sockets in the listener process; start each session separately so
	 one handshake cannot block other clients. Remove sessions on close or
	 handshake failure."

	[
		[ running ] whileTrue: [
			| accepted admitted |
			accepted := socket waitForAcceptFor: 1.
			accepted ifNotNil: [
				admitted := lock critical: [
					acceptedCount >= maxSessions ifTrue: [ false ] ifFalse: [
						acceptedCount := acceptedCount + 1.
						true ] ].
				admitted ifFalse: [ accepted destroy ] ifTrue: [
					[ self admit: accepted ] forkAt: Processor userBackgroundPriority ] ] ] ]
	on: Error do: [ :ignored | running ifTrue: [ running := false ]. PRCConnection logEvent: ( 'acceptLoop died: ' , ignored class name asString , ': ' , ( [ ignored messageText asString ] on: Error do: [ :e2 | '?' ] ) ) ]
]

{ #category : 'lifecycle' }
PRCServer >> admit: acceptedSocket [
	"Complete one session handshake in its own process. If the handshake fails,
	 release the session slot and close the socket."

	| session releaseSlot released |
	released := false.
	releaseSlot := [
		               lock critical: [
				               released ifFalse: [
						               released := true.
						               sessions remove: session ifAbsent: [ ].
						               acceptedCount := acceptedCount - 1 ] ] ].
	[
		session := PRCConnection onSocket: acceptedSocket dispatcher: dispatcher.
		handlerLimits ifNotNil: [
			session
				handlersInteractive: handlerLimits first
				bulk: handlerLimits second
				queued: handlerLimits third
				nested: handlerLimits fourth ].
		session onClose: releaseSlot.
		lock critical: [ sessions add: session ].
		session start ]
		on: Error
		do: [ :error |
			PRCConnection logError: 'admit failed:' exception: error.
			releaseSlot value.
			acceptedSocket destroy ]
]

{ #category : 'accessing' }
PRCServer >> dispatcher [
	"Answer the server-side handler registry. Install optional services or register:do: operations here; each accepted session dispatches incoming requests through it."
	^ dispatcher
]

{ #category : 'configuration' }
PRCServer >> handlersInteractive: interactive bulk: bulk queued: queued nested: nested [
	"Set limits for future accepted sessions; defaults are 4 interactive,
	 1 bulk, 64 queued and 8 nested handlers."
	({ interactive. bulk. queued. nested } allSatisfy: [ :each |
		each isInteger and: [ each between: 1 and: 128 ] ])
		ifFalse: [ self error: 'Invalid RPC handler limits' ].
	handlerLimits := { interactive. bulk. queued. nested }
]

{ #category : 'initialization' }
PRCServer >> initialize [
	super initialize.
	dispatcher := PRCDispatcher new.
	sessions := OrderedCollection new.
	lock := Mutex new.
	maxSessions := 16.
	acceptedCount := 0.
	running := false
]

{ #category : 'configuration' }
PRCServer >> maxSessions: anInteger [
	"Bound established sessions and handshakes before starting their workers."
	(anInteger isInteger and: [ anInteger between: 1 and: 128 ])
		ifFalse: [ self error: 'Invalid RPC session limit' ].
	lock critical: [ maxSessions := anInteger ]
]

{ #category : 'accessing' }
PRCServer >> port [
	"Answer the listening TCP port after startOnPort:. Passing port 0 on startup lets the system choose an available port for tests."
	^ socket localPort
]

{ #category : 'printing' }
PRCServer >> printOn: stream [

	super printOn: stream.
	socket 
		ifNotNil: [ 
			stream << '['.
			stream print: socket port. 
			stream << ': '.
			stream << socket statusString.
			stream << ']' ] 
		ifNil: [ '[not initialized]' ]
]

{ #category : 'lifecycle' }
PRCServer >> releaseAcceptProcess [
	"End the accept loop instead of waiting for it to notice. It polls with a bounded
	 wait so it would stop by itself, but a caller that has just stopped the server
	 wants the process gone now: while it lives it is a garbage-collection root, and
	 it keeps this server and the session it was handing over reachable. The loop is
	 never terminated when it is the one asking us to stop."

	| current loop |
	current := Processor activeProcess.
	loop := process.
	process := nil.
	(loop notNil and: [ loop ~~ current and: [ loop isTerminated not ] ]) ifTrue: [ loop terminate ]
]

{ #category : 'accessing' }
PRCServer >> sessions [
	"Answer a copy of the currently connected sessions so callers can inspect or close one without mutating the server’s internal collection."
	^ lock critical: [ sessions copy ]
]

{ #category : 'lifecycle' }
PRCServer >> startOnPort: port [
	"Bind a loopback listener and accept each connection into an independent
	 session. Answer the server so callers can write
	 server := PRCServer new startOnPort: 9000."

	socket := Socket newTCP: SocketAddressInformation addressFamilyINET4.
	[ socket listenOn: port backlogSize: 16 interface: (NetNameResolver addressForName: '127.0.0.1') ]
		on: Error
		do: [ :error |
			PRCConnection logEvent: ( 'bind FAILED port=' , port printString , ' ' , error class name asString , ': ' , ( [ error messageText asString ] on: Error do: [ :ignored | '?' ] ) ).
			error pass ].
	running := true.
	process := [ self acceptLoop ] forkAt: Processor userBackgroundPriority.
	PRCConnection logEvent: ( 'listening on ' , port printString ).
	^ self
]

{ #category : 'lifecycle' }
PRCServer >> stop [
	"Stop accepting clients, close the sessions that are still tracked, end the
	 listener process and let go of the announcement mirrors this server's dispatcher
	 was running on their behalf. Export registries and pending requests are cleared
	 by PRCConnection>>close."

	running := false.
	socket ifNotNil: [ socket destroy ].
	self sessions do: [ :each | each close ].
	self releaseAcceptProcess.
	dispatcher retireAnnouncementServices
]
