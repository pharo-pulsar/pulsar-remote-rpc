"
Listen on loopback for headless Pharo clients. Each accepted socket gets its own PRCConnection, export table, and reference lifetime; stopping the server closes all sessions.

Target image:
    server := PRCServer new.
    server startOnPort: 9000.
    server stop.

Optional catalog and debugger services are installed on server dispatcher before or after starting. Object.root, Object.invoke, Collection.page and reference maintenance are installed automatically for each connection.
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
	"Accept sockets in the listener process; start each session separately so one handshake cannot block other clients. Remove sessions on close or handshake failure."
	[ [ running ] whileTrue: [
		| accepted admitted |
		accepted := socket waitForAcceptFor: 1.
		accepted ifNotNil: [
			admitted := lock critical: [
				acceptedCount >= maxSessions ifTrue: [ false ] ifFalse: [
					acceptedCount := acceptedCount + 1.
					true ] ].
			admitted ifFalse: [ accepted destroy ] ifTrue: [
			[ | session releaseSlot released |
				released := false.
				releaseSlot := [ lock critical: [
					released ifFalse: [
						released := true.
						sessions remove: session ifAbsent: [ ].
						acceptedCount := acceptedCount - 1 ] ] ].
				[
					session := PRCConnection onSocket: accepted dispatcher: dispatcher.
					handlerLimits ifNotNil: [
						session handlersInteractive: handlerLimits first
							bulk: handlerLimits second queued: handlerLimits third
							nested: handlerLimits fourth ].
					session onClose: releaseSlot.
					lock critical: [ sessions add: session ].
					session start
				] on: Error do: [ :error |
					releaseSlot value.
					accepted destroy ] ] forkAt: Processor userBackgroundPriority ] ] ] ]
		on: Error do: [ :ignored | running ifTrue: [ running := false ] ]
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
		ifNotNil: [ socket printOn: stream ] 
		ifNil: [ '[not initialized]' ]
]

{ #category : 'accessing' }
PRCServer >> sessions [
	"Answer a copy of the currently connected sessions so callers can inspect or close one without mutating the server’s internal collection."
	^ lock critical: [ sessions copy ]
]

{ #category : 'lifecycle' }
PRCServer >> startOnPort: port [
	"Bind a loopback listener and accept each connection into an independent session. Answer the server so callers can write server := PRCServer new startOnPort: 9000."
	socket := Socket newTCP: SocketAddressInformation addressFamilyINET4.
	socket listenOn: port backlogSize: 16 interface: (NetNameResolver addressForName: '127.0.0.1').
	running := true.
	process := [ self acceptLoop ] forkAt: Processor userBackgroundPriority.
	^ self
]

{ #category : 'lifecycle' }
PRCServer >> stop [
	"Stop accepting clients and close the currently tracked sessions. Their export registries and pending requests are cleared by PRCConnection>>close."
	running := false.
	socket ifNotNil: [ socket destroy ].
	self sessions do: [ :session | session close ]
]
