"
The live object boundary between two Pharo images: one persistent, bidirectional session over loopback TCP. One side creates it by connecting with a local dispatcher; the other appears when PRCServer accepts. Both endpoints are peers — each can invoke operations and answer incoming requests, callbacks included — and the handshake pins both ends to the same wire protocol version and to a shared session identity, so a mismatched peer is rejected before any request is exchanged.

Ordinary sends to peer-owned objects work because the object-invocation, collection-paging and block services install themselves on both ends; named opt-in services are reached through raw calls on the dispatcher. A handler running here may call back into the image that invoked it, because the reader process only decodes and schedules while application code runs in bounded handler processes, and callback chains fail fast beyond the configured nesting depth instead of deadlocking.

References and proxies live exactly as long as the session does. Each image owns its export table; closing revokes the exported roots, fails callers still waiting, and runs close callbacks. Proxies that become garbage trigger bounded background revocations on their owner, while an explicit release is for owned resources whose lifetime must end now — cross-image cycles and externally owned resources still need application-level cleanup. A request may also opt into a failure hold: the answering image then parks a failed handler instead of unwinding, keeping the live stack inspectable until it is resumed or the hold times out.

```smalltalk
""Target image""
server := PRCServer new startOnPort: 9000.

""Client image""
remote := PRCConnection connectTo: '127.0.0.1' port: 9000 dispatcher: PRCDispatcher new.
globals := remote environment.
collection := (globals at: #OrderedCollection) new.
collection add: 42.
collection size.
remote close.
```

See PRCServer for the listening side, PRCDispatcher for the handlers each end serves, `PRCRemoteObject` and `PRCReference` for what travels the wire, and `PRCRemoteError` for structured failures raised across the session (including held failures, via PRCFailureHold and PRCDebugSession). Closing me also ends the reader, maintenance and worker loops I started and releases what I had learned about the peer, because a live process keeps everything it touches reachable.
"
Class {
	#name : 'PRCConnection',
	#superclass : 'Object',
	#instVars : [
		'socket',
		'frame',
		'dispatcher',
		'sendLock',
		'stateLock',
		'pending',
		'nextId',
		'running',
		'readerProcess',
		'onClose',
		'localEndpointId',
		'remoteEndpointId',
		'sessionId',
		'objectRegistry',
		'referenceCodec',
		'referenceTracker',
		'maintenanceProcess',
		'maintenanceWakeup',
		'maintenanceIntervalMilliseconds',
		'proxiesById',
		'releaseLock',
		'scheduler',
		'failureRegistry',
		'failureOrder',
		'failureCounter',
		'failureContexts',
		'heldFailures',
		'remoteClasses',
		'prefetchEnabled',
		'prefetchLock',
		'prefetching',
		'catalogTtlMilliseconds',
		'environmentBindings',
		'environmentLock',
		'catalogCacheLock',
		'debugSessions',
		'autoDebugFailures',
		'timeoutScheduler',
		'pendingCancellations',
		'debugCleanup',
		'remoteDebugSessions',
		'installedCommands',
		'commandInstallationLock',
		'commandClasses',
		'commandClassLock'
	],
	#classVars : [
		'TimeoutMilliseconds'
	],
	#classInstVars : [
		'wireCodecPreferences'
	],
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'defaults' }
PRCConnection class >> autoDebuggableMethods [
	"User-facing sends, commands and evaluations preserve their live target failure stack.
	Catalog and diagnostic services remain ordinary synchronous requests."

	^ #('Object.invoke' 'Block.invoke' 'Evaluator.evaluate' 'Command.execute')
]

{ #category : 'instance creation' }
PRCConnection class >> connectTo: host port: port dispatcher: aDispatcher [
	"Create and start the client-side connection to a loopback listener. The
        supplied dispatcher handles requests and notifications that arrive in
        this image, including callbacks. It need not register the built-in
        object operations; initialization installs those on both sides.
        Outbound connections auto-debug user-facing proxy failures by default.
        Opening a debugger window is a client-UI policy layered on top of the
        onDebugStarted: notification.

        remote := PRCConnection 
        	connectTo: '127.0.0.1' 
        	port: 9000 
            dispatcher: PRCDispatcher new."
	| socket connection |

	(#('127.0.0.1' 'localhost') includes: host) ifFalse: [ PRCConfigurationError signal: 'RPC permits loopback connections only' ].
	
	socket := Socket newTCP: SocketAddressInformation addressFamilyINET4.
	
	^ [ socket connectTo: (NetNameResolver addressForName: host) port: port.
		connection := self onSocket: socket dispatcher: aDispatcher.
		connection start.
		connection autoDebugFailures: self defaultAutoDebugFailures.
		connection 
	] 
	on: Error 
	do: [ :error |
		socket destroy.
		error pass ]
]

{ #category : 'defaults' }
PRCConnection class >> defaultAutoDebugFailures [
	"Mark user-facing proxy sends as debuggable for new outbound connections."
	^ true
]

{ #category : 'initialize' }
PRCConnection class >> initialize [

	TimeoutMilliseconds := 3000.
	wireCodecPreferences := #( 'soil' 'ston' 'msgpack' )
]

{ #category : 'instance creation' }
PRCConnection class >> onSocket: aSocket dispatcher: aDispatcher [
	"Construct one session around an already accepted socket. PRCServer starts it after arranging close cleanup; direct clients normally use connectTo:port:dispatcher:."
	^ self new initializeOnSocket: aSocket dispatcher: aDispatcher
]

{ #category : 'accessing' }
PRCConnection class >> protocolVersion [
	"Version 15 scopes anonymous command classes to sessions and preserves their reference identity."

	^ 15
]

{ #category : 'accessing' }
PRCConnection class >> wireCodecPreferences [
	"Wire codec names this endpoint accepts, most preferred first. Hello
	announces this list and both ends install the first name both offer.
	Legacy peers that announce no list stay on msgpack, which must therefore
	remain listed."

	^ wireCodecPreferences
]

{ #category : 'accessing' }
PRCConnection class >> wireCodecPreferences: aNameList [
	"Reorder or extend this endpoint's codec preferences; only future
	negotiations see the change, never a live session."

	wireCodecPreferences := aNameList copy
]

{ #category : 'accessing' }
PRCConnection class >> wireShapeFingerprint [
	"Digest the shape every Soil frame depends on: each wire object class with
	its instance variables. Two images answer the same fingerprint exactly
	when a Soil cluster built in one materializes in the other. MessagePack
	and STON lower envelopes to named maps, so they need no match."

	^ ( String streamContents: [ :stream |
		( PRCWireObject withAllSubclasses asArray sort: [ :a :b | a name <= b name ] )
			do: [ :each |
				stream
					nextPutAll: each name asString;
					nextPut: $:;
					nextPutAll: each instVarNames asString;
					nextPut: $. ] ] ) hash
]

{ #category : 'timeouts' }
PRCConnection >> abandonPending: aCall [

	(self removePending: aCall) ifFalse: [ ^ self ].
	self sendCancellationFor: aCall identifier.
	aCall failWith: (PRCCallInterrupted new messageText: 'RPC call was interrupted')
]

{ #category : 'accessing' }
PRCConnection >> addOnClose: aBlock [
	"Append a close callback without losing earlier callbacks. If the session has already closed, run the block immediately; otherwise it runs once at close."
	| alreadyClosed previous |
	alreadyClosed := stateLock critical: [
		running ifFalse: [ true ] ifTrue: [
			previous := onClose.
			onClose := previous ifNil: [ aBlock ] ifNotNil: [
				[ previous value. aBlock value ] ].
			false ] ].
	alreadyClosed ifTrue: [ aBlock value ]
]

{ #category : 'commands' }
PRCConnection >> adoptCommandClasses: aDictionary [

	commandClassLock critical: [
		stateLock critical: [
			running ifFalse: [
				PRCConnectionClosed signal: 'RPC connection closed' ].
			commandClasses ifNotEmpty: [
				self error: 'The reconnecting session already installed commands' ].
			commandClasses := aDictionary ] ]
]

{ #category : 'private' }
PRCConnection >> answerRequest: identifier method: method parameters: parameters [  

	^ self answerRequest: identifier method: method parameters: parameters hold: nil
]

{ #category : 'private' }
PRCConnection >> answerRequest: identifier method: method parameters: parameters hold: holdMilliseconds [
	^ self answerRequest: identifier method: method parameters: parameters hold: holdMilliseconds debug: false
]

{ #category : 'private' }
PRCConnection >> answerRequest: identifier method: method parameters: parameters hold: holdMilliseconds debug: debug [
	"Dispatch one request. Normal requests run in this scheduler worker. A debug
	 request runs in its own process so a suspended live session never consumes
	 a worker; that process answers the pending call when it proceeds."
	debug
		ifTrue: [ ^ self forkDebuggableRequest: identifier method: method parameters: parameters ]
		ifFalse: [ ^ self executeRequest: identifier method: method parameters: parameters hold: holdMilliseconds ]
]

{ #category : 'debug sessions' }
PRCConnection >> autoDebugFailures [
	"Answer whether top-level interactive calls are marked as debuggable automatically."
	^ autoDebugFailures == true
]

{ #category : 'debug sessions' }
PRCConnection >> autoDebugFailures: aBoolean [
	autoDebugFailures := aBoolean == true
]

{ #category : 'sending' }
PRCConnection >> call: methodName with: parameters debug: debug [
	"Send a debuggable request and wait without a deadline: a live debug session may keep the handler suspended until the peer proceeds or terminates. Closing the connection still fails the pending call."
	| call |
	call := self request: methodName with: parameters lane: (self laneFor: methodName) hold: nil debug: debug.
	^ [ call wait ] on: Error do: [ :error |
		(self removePending: call) ifTrue: [ self sendCancellationFor: call identifier ].
		error pass ]
]

{ #category : 'sending' }
PRCConnection >> call: methodName with: parameters timeoutMilliseconds: milliseconds [
	"Send a named RPC operation to the peer and wait for its reply.
	 A debuggable call waits without a deadline: a live session holds the
	 handler suspended until the peer proceeds or terminates. Other calls keep
	 the timeout and cancel queued work. Connection close still fails every
	 pending call.

	 remote call: 'ping' with: nil timeoutMilliseconds: 3000."
	| call |
	call := self request: methodName with: parameters.
	^ [ call isDebug
		  ifTrue: [ call wait ]
		  ifFalse: [ call waitForMilliseconds: milliseconds ] ]
		  on: Error
		  do: [ :error |
				  (self removePending: call) ifTrue: [ self sendCancellationFor: call identifier ].
				  error pass ]
]

{ #category : 'sending' }
PRCConnection >> call: methodName with: parameters timeoutMilliseconds: milliseconds debug: debug [
	"Send a named request with an explicit debug flag. A debug call waits
	 without a deadline while a live session keeps the handler suspended."
	| call |
	call := self request: methodName with: parameters lane: (self laneFor: methodName) hold: nil debug: debug.
	^ [ call isDebug
		  ifTrue: [ call wait ]
		  ifFalse: [ call waitForMilliseconds: milliseconds ] ]
		  on: Error
		  do: [ :error |
				  (self removePending: call) ifTrue: [ self sendCancellationFor: call identifier ].
				  error pass ]
]

{ #category : 'sending' }
PRCConnection >> call: methodName with: parameters timeoutMilliseconds: milliseconds hold: holdMilliseconds [
	"Send a named request whose failure, if any, parks the answering worker
	for holdMilliseconds so the peer can inspect the live handler stack and
	resume it. The reply itself arrives as usual; only the handler's lifetime
	on the answering side is extended."

	| call |
	call := self request: methodName with: parameters hold: holdMilliseconds.
	^ [ call waitForMilliseconds: milliseconds ] on: Error do: [ :error |
		(self removePending: call) ifTrue: [ self sendCancellationFor: call identifier ].
		error pass ]
]

{ #category : 'sending' }
PRCConnection >> call: methodName with: parameters timeoutMilliseconds: milliseconds lane: lane [
	"Choose interactive or bulk explicitly for a named operation."
	| call |
	call := self request: methodName with: parameters lane: lane.
	^ [ call waitForMilliseconds: milliseconds ] on: Error do: [ :error |
		(self removePending: call) ifTrue: [ self sendCancellationFor: call identifier ].
		error pass ]
]

{ #category : 'cancellation' }
PRCConnection >> cancelRequest: aCall [
	"Stop queued work on the peer when possible. Running work is allowed to
	 finish, but its response is discarded."

	(self removePending: aCall) ifFalse: [ ^ false ].
	aCall failWith: (PRCRemoteError localCode: 'Canceled' message: 'RPC request canceled').
	self sendCancellationFor: aCall identifier.
	^ true
]

{ #category : 'accessing' }
PRCConnection >> canonicalFacadeFor: aProxy [
	"Named classes share one facade per name and connection. Anonymous classes retain reference identity instead of sharing their generated display name."
	
	( PRCRemoteObject localClassOf: aProxy ) == PRCRemoteClass ifFalse: [ ^ aProxy ].
	
	(aProxy prcReference metadata at: 'anonymousClass' ifAbsent: [ false ])
		ifTrue: [ ^ aProxy ].
	^ remoteClasses
		at: aProxy prcRemoteClassName
		ifAbsentPut: [ aProxy ]
]

{ #category : 'accessing' }
PRCConnection >> catalogTtlMilliseconds [
	^ catalogTtlMilliseconds ifNil: [ catalogTtlMilliseconds := 60000 ]
]

{ #category : 'accessing' }
PRCConnection >> catalogTtlMilliseconds: anInteger [
	catalogTtlMilliseconds := anInteger
]

{ #category : 'lifecycle' }
PRCConnection >> close [
	"Close the session, revoke its exported roots, fail outstanding callers, and run close callbacks. Server stop and socket loss also lead to this cleanup."
	self closeWithReason: 'RPC connection closed'
]

{ #category : 'lifecycle' }
PRCConnection >> closeWithReason: reason [
	"Capture ownership atomically, unblock callers, then end sessions and loops."
	| outstanding wasOpen debugSessionsToClose callbacks cleanupToClose remoteSessionsToClose |

	outstanding := stateLock critical: [
		| values |
		wasOpen := running.
		running := false.
		debugSessionsToClose := (debugSessions ifNil: [ Dictionary new ]) values asArray.
		debugSessions := Dictionary new.
		remoteSessionsToClose := (remoteDebugSessions ifNil: [ #() ]) asArray.
		remoteDebugSessions := OrderedCollection new.
		cleanupToClose := (debugCleanup ifNil: [ #() ]) asArray.
		debugCleanup := OrderedCollection new.
		callbacks := onClose.
		onClose := nil.
		values := pending values asArray.
		pending removeAll.
		pendingCancellations ifNotNil: [ pendingCancellations removeAll ].
		objectRegistry clear.
		referenceTracker clear.
		proxiesById removeAll.
		values ].

	self releaseReadCaches.
	socket destroy.
	outstanding do: [ :call |
		call failWith: (PRCLocalConnectionClosed
			localCode: 'ConnectionClosed'
			message: reason) ].
	(cleanupToClose , remoteSessionsToClose) do: [ :each |
		[ each markEnded ]
			on: Error
			do: [ :e |
				Smalltalk logDuring: [ :logger |
					logger nextPutAll: 'RPC session-end notification failed: ';
						nextPutAll: e messageText; cr ] ] ].
	timeoutScheduler ifNotNil: [ timeoutScheduler stop ].
	scheduler stop.
	maintenanceWakeup signal.
	self releaseProcesses.
	debugSessionsToClose do: [ :each |
		[ each shutdown ] on: Error do: [ :e | nil ] ].
	wasOpen ifTrue: [
		callbacks ifNotNil: [ callbacks value ] ]
]

{ #category : 'accessing' }
PRCConnection >> collectionFor: aReference [
	"Answer the paging proxy for a remote ordered collection. proxyFor: already selects PRCRemoteCollection for Array and OrderedCollection targets; this method names the intent at explicit call sites and stays the documented entry point."
	^ self proxyFor: aReference
]

{ #category : 'commands' }
PRCConnection >> commandClassNamed: aName [

	^ stateLock critical: [
		running ifFalse: [
			PRCConnectionClosed signal: 'RPC connection closed' ].
		commandClasses at: aName asSymbol ifAbsent: [ nil ] ]
]

{ #category : 'debug sessions' }
PRCConnection >> consumeRequestRestarted: identifier [
	| key |
	( Smalltalk includesKey: #PRCRestartedRequests ) ifFalse: [ ^ false ].
	key := localEndpointId , ':' , identifier printString.
	^ ( Smalltalk at: #PRCRestartedLock ) critical: [
		( Smalltalk at: #PRCRestartedRequests ) removeKey: key ifAbsent: [ false ] ]
]

{ #category : 'private' }
PRCConnection >> debugSessionAt: anIdentifier [
	^ self debugSessions at: anIdentifier ifAbsent: [ nil ]
]

{ #category : 'debug sessions' }
PRCConnection >> debugSessionForRequest: identifier [
	^ self debugSessions detect: [ :each | each requestId = identifier ] ifNone: [ nil ]
]

{ #category : 'private' }
PRCConnection >> debugSessions [
	^ debugSessions ifNil: [ debugSessions := Dictionary new ]
]

{ #category : 'commands' }
PRCConnection >> detachCommandClasses [

	^ commandClassLock critical: [
		stateLock critical: [
			| previous |
			running ifFalse: [
				PRCConnectionClosed signal: 'RPC connection closed' ].
			previous := commandClasses.
			commandClasses := Dictionary new.
			previous ] ]
]

{ #category : 'diagnostics' }
PRCConnection >> diagnostics [
	| snapshot |

	snapshot := scheduler diagnostics.
	snapshot at: 'pending' put: self pendingCount.
	snapshot at: 'exported' put: self exportedCount.
	snapshot at: 'deadlines' put: self timeoutScheduler size.
	snapshot at: 'pendingCancellations' put: (stateLock critical: [ pendingCancellations ifNil: [ 0 ] ifNotNil: [ pendingCancellations size ] ]).
	snapshot at: 'debugCleanup' put: (stateLock critical: [ debugCleanup ifNil: [ 0 ] ifNotNil: [ debugCleanup size ] ]).
	^ snapshot
]

{ #category : 'accessing' }
PRCConnection >> dispatcher [
	"Answer the handlers installed in this image. Register notification and callback names here before asking the peer to send them."
	^ dispatcher
]

{ #category : 'private' }
PRCConnection >> dropExportedReferences: entries [
^ stateLock critical: [
    running ifFalse: [ PRCConnectionClosed signal: 'RPC connection closed' ].
    objectRegistry dropReferences: entries ]
]

{ #category : 'accessing' }
PRCConnection >> dropRemoteClassNamed: aName [
	catalogCacheLock critical: [
		remoteClasses removeKey: aName asString ifAbsent: [ ].
		remoteClasses removeKey: aName asString , ' class' ifAbsent: [ ] ]
]

{ #category : 'private' }
PRCConnection >> environment [
	"Bootstrap the target Smalltalk globals as a proxy without a catalog.
        For example, (remote environment at: #OrderedCollection) new constructs
        an object in the target image. The root is scoped to this connection."
^ self objectFor: (self call: 'Object.root' with: nil timeoutMilliseconds: 3000)
]

{ #category : 'accessing' }
PRCConnection >> environmentBindingsFor: aFacade [
	| key entry |
	key := aFacade prcEnvironmentKey.
	entry := environmentLock critical: [ environmentBindings at: key ifAbsent: [ nil ] ].
	entry ifNotNil: [
		( entry isExpiredFor: self catalogTtlMilliseconds ) ifTrue: [ self prefetchEnvironmentBindingsFor: aFacade ].
		^ entry ].
	^ self loadEnvironmentBindingsFor: aFacade
]

{ #category : 'initialization' }
PRCConnection >> exchangeHello [
	"Announce this endpoint and read the peer''s announcement. Hello crosses the
	 socket on the initial codec, so the legacy wire-map shape of
	 PRCHelloMessage is the bootstrap format both peers understand before
	 negotiation. The shape fingerprint rides along so Soil is only negotiated
	 with an image that has the same envelope definitions. Anything that is not
	 an announcement is refused on the wire before the socket goes away."

	| raw |
	frame write: ( PRCHelloMessage
			version: self class protocolVersion
			endpoint: localEndpointId
			codecNames: ( self class wireCodecPreferences select: [ :name | ( PRCWireCodec wireCodecNamed: name ) notNil ] )
			shape: self class wireShapeFingerprint )
		to: socket.
	raw := frame readFrom: socket timeoutSeconds: 5.
	( self looksLikeHello: raw ) ifFalse: [
		self rejectHandshake: 'Protocol: expected hello frame, got '
			, ( [ ( raw at: 'kind' ) asString ] on: Error do: [ :ignored | raw class name ] ).
		PRCMessageError signal: 'Expected hello frame' ].
	^ PRCHelloMessage fromWireMap: raw
]

{ #category : 'commands' }
PRCConnection >> executeCommand: aClass arguments: argumentsArray lane: aLane [
	| reference parameters response |

	(argumentsArray isArray and: [
		aLane isNil or: [ #('interactive' 'bulk') includes: aLane ] ])
		ifFalse: [ PRCInvalidParametersError signal: 'Invalid command arguments or lane' ].
	reference := self referenceFor: aClass.
	self validateRemoteReference: reference.
	parameters := Dictionary newFrom: {
		'receiver' -> reference.
		'arguments' -> (argumentsArray collect: [ :each |
			PRCValueTransfer on: each copyContainers: true ]) }.
	response := aLane = 'bulk'
		ifTrue: [
			self call: 'Command.execute' with: parameters
				timeoutMilliseconds: 10000 lane: 'bulk' ]
		ifFalse: [
			self call: 'Command.execute' with: parameters
				timeoutMilliseconds: TimeoutMilliseconds ].
	^ self objectFor: response
]

{ #category : 'private' }
PRCConnection >> executeDebuggableRequest: identifier method: method parameters: parameters [
	"Dispatch a debuggable request in the current (dedicated) process. On
	failure, create the live session while the signaler context is still valid,
	then suspend this process. A restarted request answers its eventual result
	instead of the original failure."
	| result failure failureContext boundary |
	[
		boundary := thisContext.
		result := dispatcher dispatch: method with: parameters in: self ]
		on: Error
		do: [ :error |
			self consumeRequestRestarted: identifier.
			failure := error.
			failureContext := ( error isKindOf: PRCRemoteError )
				                  ifTrue: [ nil ]
				                  ifFalse: [ self snapshotSignalerContextOf: error ].
			[ error signalerContext notNil
				ifTrue: [ self startDebugSessionFor: error request: identifier boundary: boundary ] ]
				on: Error do: [ :ignored | nil ] ].
	( self consumeRequestRestarted: identifier ) ifTrue: [ failure := nil ].
	( scheduler isCancelled: identifier ) ifTrue: [ ^ self ].
	[
		failure ifNotNil: [
			self sendFailure: failure request: identifier context: failureContext hold: nil ] ifNil: [
				[
					self send: ( PRCResultMessage id: identifier value: result ) ]
				on: Error
				do: [ :error | self isRunning ifTrue: [ self sendError: error messageText code: 'ResultEncoding' request: identifier ] ] ] ]
	on: Error
	do: [ :ignored |  ]

]

{ #category : 'private' }
PRCConnection >> executeRequest: identifier method: method parameters: parameters hold: holdMilliseconds [
	"Dispatch one normal request and answer success or sendFailure."
	| result failure failureContext |
	[ result := dispatcher dispatch: method with: parameters in: self ]
		on: Error
		do: [ :error |
			failure := error.
			failureContext := ( error isKindOf: PRCRemoteError )
			                  ifTrue: [ nil ]
			                  ifFalse: [ self snapshotSignalerContextOf: error ] ].
	(scheduler isCancelled: identifier) ifTrue: [ ^ self ].
	[
		failure ifNotNil: [
			self sendFailure: failure request: identifier context: failureContext hold: holdMilliseconds ] ifNil: [
				[
					self send: ( PRCResultMessage id: identifier value: result ) ]
					on: Error
					do: [ :error | self isRunning ifTrue: [ self sendError: error messageText code: 'ResultEncoding' request: identifier ] ] ] ]
		on: Error
		do: [ :ignored |  ]

]

{ #category : 'timeouts' }
PRCConnection >> expirePending: aCall [

	(self removePending: aCall) ifFalse: [ ^ false ].
	self sendCancellationFor: aCall identifier.
	aCall failWith: (PRCCallTimeout new messageText: 'RPC timeout').
	^ true
]

{ #category : 'private' }
PRCConnection >> export: anObject [
	"Explicitly give anObject a stable ID in this session and answer its
        PRCReference descriptor. The registry roots this object immediately,
        even if the descriptor is never sent. Release an unused explicit export
        or close the session. Ordinary invocation results use automatic export
        instead and do not need this method."
| identifier |
(PRCRemoteObject isProxy: anObject) ifTrue: [ ^ self referenceFor: anObject ].
identifier := stateLock critical: [
    running ifFalse: [ PRCConnectionClosed signal: 'RPC connection closed' ].
    objectRegistry idFor: anObject ].
^ PRCReference session: sessionId owner: localEndpointId id: identifier
    metadata: ( PRCReference metadataFor: anObject )
]

{ #category : 'accessing' }
PRCConnection >> exportedCount [
	"Answer the number of objects currently held by this session on behalf of the peer. Useful for diagnostics; a live application root is independent of this count." 
	
	^ objectRegistry size
]

{ #category : 'accessing' }
PRCConnection >> facadeForProxy: aProxy [
	"Answer a local class facade for a proxy that represents a class. Peers from an older image may not tag class references, so the decoded value can be a plain PRCRemoteObject; upgrade it here once, so completion and styling always receive a facade."
	( PRCRemoteObject localClassOf: aProxy ) == PRCRemoteClass ifTrue: [ ^ aProxy ].
	^ PRCRemoteClass on: self reference: aProxy prcReference
]

{ #category : 'accessing' }
PRCConnection >> failureAt: anId [
	"Answer the locally kept handler failure for this connection's failure ID,
	or nil when it was evicted. Object.error serves this to the peer."

	^ stateLock critical: [ failureRegistry at: anId ifAbsent: [ nil ] ]
]

{ #category : 'accessing' }
PRCConnection >> failureContextAt: anId [  
	"Answer the frozen signaler stack kept for this connection's failure ID,
	or nil when it was evicted or never captured. Object.error serves this
	to the peer."

	^ stateLock critical: [ failureContexts at: anId ifAbsent: [ nil ] ]
]

{ #category : 'accessing' }
PRCConnection >> failureContextDepthLimit [  
	"Number of stack frames kept per captured failure stack, deepest first.
	Keeps a deep failure from pinning the connection through its copies."

	^ 64
]

{ #category : 'accessing' }
PRCConnection >> failureRegistrySize [
	"Number of handler failures kept per connection for remoteError resolution."

	^ 16
]

{ #category : 'private' }
PRCConnection >> failureSummaryFor: anError [
	"Answer a self-contained one-line description of a local failure. messageText
	may be nil or empty (Error new signal), so fall back to the description and
	always name the failing class."

	| text |
	text := anError messageText.
	text ifNil: [ text := anError description ].
	text isEmpty ifTrue: [ text := anError description ].
	^ text , ' (' , anError class name , ')'
]

{ #category : 'private' }
PRCConnection >> flushCancellations [
	| identifiers |

	identifiers := stateLock critical: [
		| batch |
		pendingCancellations ifNil: [ pendingCancellations := OrderedCollection new ].
		batch := pendingCancellations asArray.
		pendingCancellations removeAll.
		batch ].
	identifiers do: [ :each |
		[ self send: (PRCCancelMessage id: each) ]
			on: Error
			do: [ :e | nil ] ]
]

{ #category : 'private' }
PRCConnection >> flushCollectedReferences [
	"Serialize maintenance flushes to avoid duplicate concurrent batches. Acknowledge only IDs and generations accepted by the owner; failed or stale drops remain available for a later retry."
^ releaseLock critical: [
    | entries |
    entries := referenceTracker collectedReferences.
    1 to: entries size by: 1000 do: [ :start |
        | batch acknowledged |
        batch := entries copyFrom: start to: (start + 999 min: entries size).
        acknowledged := self call: 'Object.drop' with: batch timeoutMilliseconds: 3000.
        referenceTracker acknowledgeDrops: acknowledged ].
    entries size ]
]

{ #category : 'debug sessions' }
PRCConnection >> forgetDebugCleanup: aSession [

	stateLock critical: [
		debugCleanup ifNotNil: [ debugCleanup remove: aSession ifAbsent: [ ] ] ]
]

{ #category : 'receiving' }
PRCConnection >> forgetPending: anIdentifier [
	| call |

	call := stateLock critical: [ pending removeKey: anIdentifier ifAbsent: [ nil ] ].
	call ifNotNil: [ call retireDeadline ].
	^ call
]

{ #category : 'debugging' }
PRCConnection >> forgetRemoteDebugSession: aSession [

	stateLock critical: [
		remoteDebugSessions ifNotNil: [
			remoteDebugSessions removeAllSuchThat: [ :each | each == aSession ] ] ]
]

{ #category : 'private' }
PRCConnection >> forkDebuggableRequest: identifier method: method parameters: parameters [
	"Run a debuggable request in its own process. The scheduler worker returns
	 immediately; the execution process answers success, or suspends inside a
	 live DebugSession until the peer proceeds or terminates."
	[ self executeDebuggableRequest: identifier method: method parameters: parameters ]
		forkAt: Processor userBackgroundPriority
		named: 'PRC debugged request'
]

{ #category : 'receiving' }
PRCConnection >> handleCancel: aCancelMessage [
	scheduler cancel: aCancelMessage identifier

]

{ #category : 'receiving' }
PRCConnection >> handleFailure: aFailureMessage [
	| call errorClass |

	call := self forgetPending: aFailureMessage identifier.
	call ifNil: [ ^ self ].
	errorClass := (call isDebug
		and: [ aFailureMessage code = 'DebugTerminated'
		and: [ aFailureMessage failureId isNil ] ])
		ifTrue: [ PRCRemoteDebugTerminated ]
		ifFalse: [ PRCRemoteError ].
	call failWith: (errorClass
		fromFailureMessage: aFailureMessage
		connection: self)
]

{ #category : 'receiving' }
PRCConnection >> handleNotification: aNotificationMessage [
	"Resolve owner references on the reader; an undecodable notification is
	 dropped silently, matching the no-reply contract."

	[ aNotificationMessage parameters: ( referenceCodec decode: aNotificationMessage parameters ) ]
		on: Error
		do: [ :decodeError | ^ self ].
	scheduler submit: aNotificationMessage

]

{ #category : 'receiving' }
PRCConnection >> handleRequest: aRequestMessage [
	| decodingError status |
	"Resolve owner references on the reader before a later drop can overtake
	 this call; the decoded message itself then becomes the queued job."

	[ aRequestMessage parameters: ( referenceCodec decode: aRequestMessage parameters ) ]
	on: Error
	do: [ :decodeError | decodingError := decodeError messageText ].
	
	decodingError ifNotNil: [
		[
			[ self sendError: decodingError code: 'ParameterDecoding' request: aRequestMessage identifier ]
			on: Error
			do: [ :ignored |  ] 
		] forkAt: Processor userBackgroundPriority.
		^ self ].
		
	status := scheduler submit: aRequestMessage.
	status = #overloaded ifTrue: [ 
		self sendError: 'RPC handler capacity exhausted' code: 'Overloaded' request: aRequestMessage identifier ].
	status = #depth ifTrue: [ 
		self sendError: 'RPC callback depth exceeded' code: 'CallbackDepth' request: aRequestMessage identifier ]
]

{ #category : 'receiving' }
PRCConnection >> handleResult: aResultMessage [
	| call result |
	call := self forgetPending: aResultMessage identifier.
	"Decode even a late response: its unused exports must become collectible."
	[
		result := referenceCodec decode: aResultMessage value.
		call ifNotNil: [ call completeWith: result ] ]
		on: Error
		do: [ :decodeError |
			call ifNotNil: [
				call failWith: ( PRCRemoteError
					 code: 'ResponseDecoding'
					 message: 'ResponseDecoding: ' , decodeError messageText ) ] ]

]

{ #category : 'configuration' }
PRCConnection >> handlersInteractive: interactive bulk: bulk queued: queued nested: nested [
	"Configure bounded execution before start."
	scheduler interactive: interactive bulk: bulk queued: queued nested: nested
]

{ #category : 'initialization' }
PRCConnection >> initializeOnSocket: aSocket dispatcher: aDispatcher [

	socket := aSocket.
	dispatcher := aDispatcher.
	frame := PRCFrame new.
	sendLock := Mutex new.
	stateLock := Mutex new.
	pending := Dictionary new.
	nextId := 1.
	localEndpointId := UUID new asString.
	objectRegistry := PRCObjectRegistry new.
	referenceTracker := PRCReferenceTracker new.
	proxiesById := Dictionary new.
	releaseLock := Mutex new.
	scheduler := PRCRequestScheduler on: self.
	maintenanceWakeup := Semaphore new.
	maintenanceIntervalMilliseconds := 15000.
	failureRegistry := Dictionary new.
	failureContexts := Dictionary new.
	heldFailures := Dictionary new.
	failureOrder := OrderedCollection new.
	failureCounter := 0.
	debugSessions := Dictionary new.
	autoDebugFailures := true.
	remoteClasses := Dictionary new.
	prefetchEnabled := true.
	prefetching := Set new.
	prefetchLock := Mutex new.
	catalogTtlMilliseconds := 60000.
	environmentBindings := Dictionary new.
	environmentLock := Mutex new.
	catalogCacheLock := Mutex new.
	PRCObjectService installOn: dispatcher.
	PRCCollectionService installOn: dispatcher.
	PRCBlockService installOn: dispatcher.
	PRCClassService installOn: dispatcher.
	PRCEnvironmentService installOn: dispatcher.
	PRCClassChangeService installIfAbsentOn: dispatcher.
	PRCMethodChangeService installIfAbsentOn: dispatcher.
	PRCEvaluatorService installOn: dispatcher.
	PRCCommandService installOn: dispatcher.
	installedCommands := IdentityDictionary new.
	commandInstallationLock := Mutex new.
	commandClasses := Dictionary new.
	commandClassLock := Mutex new.
	PRCDebugSessionService installOn: dispatcher.
	PRCMethodCatalogService installOn: dispatcher.
	PRCClassCatalogService installOn: dispatcher.

	dispatcher register: 'RPC.diagnostics' withSessionDo: [ :ignored :session | session diagnostics ].
	dispatcher register: 'Classes.changed' withSessionDo: [ :payload :arriving | arriving remoteClassChanged: payload ].
	dispatcher register: 'Methods.changed' withSessionDo: [ :payload :arriving | arriving remoteMethodChanged: payload ].

	timeoutScheduler := PRCTimeoutScheduler new.
	pendingCancellations := OrderedCollection new.
	debugCleanup := OrderedCollection new.
	remoteDebugSessions := OrderedCollection new.
	running := false
]

{ #category : 'commands' }
PRCConnection >> installCommandNamed: nameString bytes: byteArray using: installationBlock [
	| candidate |

	^ commandClassLock critical: [
		candidate := self commandClassNamed: nameString.
		candidate ifNotNil: [
			(candidate propertyAt: #prcCommandBytes) = byteArray
				ifFalse: [
					self error: 'Command definition is already in use: ', nameString ] ].
		candidate ifNil: [
			candidate := installationBlock value.
			candidate propertyAt: #prcCommandBytes put: byteArray.
			stateLock critical: [
				running ifFalse: [
					PRCConnectionClosed signal: 'RPC connection closed' ].
				commandClasses at: nameString asSymbol put: candidate ] ].
		candidate ]
]

{ #category : 'private' }
PRCConnection >> installNegotiatedCodec: hello [
	"Install the codec both peers announced before any application frame crosses
	 the socket. Both ends compute the winner from the same two announcements,
	 so they cannot pick different codecs. A peer that announced no list stays
	 on msgpack. Soil frames are materialized instances, so it is selectable
	 only when both ends report the same wire shape fingerprint; a peer that
	 predates the shape key reports nil, which drops Soil and leaves STON,
	 whose named-key envelopes tolerate definition drift."

	| localNames remoteNames baseNames chosenName |

	localNames := self class wireCodecPreferences
		select: [ :name | ( PRCWireCodec wireCodecNamed: name ) isNotNil ].

	remoteNames := hello codecNames asArray.
	remoteNames isEmpty ifTrue: [ remoteNames := #( 'msgpack' ) ].
	( hello shape = self class wireShapeFingerprint ) ifFalse: [
		localNames := localNames copyWithout: 'soil'.
		remoteNames := remoteNames copyWithout: 'soil' ].
	baseNames := localEndpointId < remoteEndpointId
		             ifTrue: [ localNames ]
		             ifFalse: [ remoteNames ].
	chosenName := baseNames
		detect: [ :name | ( localNames includes: name ) and: [ remoteNames includes: name ] ]
		ifNone: [ 'msgpack' ].
	frame codec: ( PRCWireCodec wireCodecNamed: chosenName ) new
]

{ #category : 'accessing' }
PRCConnection >> invalidateAllClassCatalogs [
	| facades |
	facades := catalogCacheLock critical: [ remoteClasses values asArray ].
	facades do: [ :facade |
		( PRCRemoteObject localClassOf: facade ) == PRCRemoteClass
			ifTrue: [ facade prcInvalidateCatalog ] ]
]

{ #category : 'accessing' }
PRCConnection >> invalidateEnvironmentBindings [
	environmentLock critical: [ environmentBindings removeAll ]
]

{ #category : 'accessing' }
PRCConnection >> invalidateEnvironmentBindingsForKey: aKey [
	environmentLock critical: [ environmentBindings removeKey: aKey ifAbsent: [ ] ]
]

{ #category : 'accessing' }
PRCConnection >> invalidateRemoteClassNamed: aName [
	"Drop cached class data for aName, instance and class side."
	| facades |
	facades := catalogCacheLock critical: [
		{ aName asString . aName asString , ' class' } collect: [ :each |
			remoteClasses at: each ifAbsent: [ nil ] ] ].
	facades do: [ :facade |
		facade ifNotNil: [
			( PRCRemoteObject localClassOf: facade ) == PRCRemoteClass
				ifTrue: [ facade prcInvalidateCatalog ] ] ]
]

{ #category : 'invoking' }
PRCConnection >> invoke: anObject selector: selector arguments: arguments [
	"Wrap each application argument individually. The argument array and request map are 
	 structural. An argument may copy a literal-closed container, which is what lets the 
	 peer iterate a small client collection with its own blocks; anything aliased, larger, 
	 or holding objects stays one reference."
	| descriptor parameters |
	descriptor := self referenceFor: anObject.
	self validateRemoteReference: descriptor.
	parameters := Dictionary newFrom: {
			              ('receiver' -> descriptor).
			              ('selector' -> selector asString).
			              ('arguments' -> (arguments collect: [ :each | PRCValueTransfer on: each copyContainers: true ])) }.

	^ self objectFor: (self call: 'Object.invoke' with: parameters timeoutMilliseconds: TimeoutMilliseconds)
]

{ #category : 'accessing' }
PRCConnection >> isHoldingFailure: anId [
	"Answer whether a failed handler on this connection is parked waiting for
	the peer to inspect the live failure and release it."

	^ stateLock critical: [ (heldFailures at: anId ifAbsent: [ nil ]) notNil ]
]

{ #category : 'testing' }
PRCConnection >> isRunning [
	^ stateLock critical: [ running ]
]

{ #category : 'private' }
PRCConnection >> laneFor: methodName [
	"Named test and browser operations run on the bulk lane; the ordinary
	object path is interactive."

	^ (#('Tests.run' 'Debug.startTest' 'Classes.open' 'Packages.open'
		'Methods.open' 'Methods.protocols') includes: methodName)
		ifTrue: [ 'bulk' ] ifFalse: [ 'interactive' ]
]

{ #category : 'accessing' }
PRCConnection >> leaseClock: aBlock [
	objectRegistry clock: aBlock
]

{ #category : 'accessing' }
PRCConnection >> leaseMilliseconds: anInteger [
	"Opt into a finite owner-side lease for compatibility experiments. Normal sessions retain live references without a time limit, so long pauses do not invalidate them."
	objectRegistry leaseMilliseconds: anInteger
]

{ #category : 'accessing' }
PRCConnection >> loadEnvironmentBindingsFor: aFacade [
	| chunks entry |
	chunks := [ self
		call: 'Environment.bindings'
		with: ( Dictionary newFrom: { 'receiver' -> aFacade prcReference } )
		timeoutMilliseconds: 5000 ]
		on: Error do: [ :error | #() ].
	entry := PRCEnvironmentBindings fromChunks: chunks.
	environmentLock critical: [ environmentBindings at: aFacade prcEnvironmentKey put: entry ].
	^ entry
]

{ #category : 'accessing' }
PRCConnection >> localEndpointId [ 
	
	^ localEndpointId
]

{ #category : 'testing' }
PRCConnection >> looksLikeHello: raw [
	"Hello arrives either as the bootstrap wire map (legacy MessagePack keys)
	 or, from a peer that already speaks an envelope dialect, as a real
	 PRCHelloMessage. Anything else is not an announcement and must not be
	 silently coerced into one."

	| kind |
	( [ raw isHello ] on: Error do: [ :e | false ] ) ifTrue: [ ^ true ].
	kind := [ raw at: 'kind' ] on: Error do: [ :e | nil ].
	^ kind = 'hello'
]

{ #category : 'accessing' }
PRCConnection >> maintenanceIntervalMilliseconds: anInteger [
	"Set the optional lease-renewal interval in milliseconds (10 through 60000) and wake maintenance. Collected references are checked at least once per bounded maintenance wait, regardless of the renewal interval."
	(anInteger isInteger and: [ anInteger between: 10 and: 60000 ])
		ifFalse: [ PRCConfigurationError signal: 'Invalid RPC maintenance interval' ].
	maintenanceIntervalMilliseconds := anInteger.
	maintenanceWakeup signal
]

{ #category : 'private' }
PRCConnection >> maintenanceLoop [
	"Sweep weak cache slots and optional expired leases every bounded wait; flush collected references independently of lease renewal so a paused image does not lose normal live handles."
| lastRenewal now |
lastRenewal := Time millisecondClockValue.
[ self isRunning ] whileTrue: [
    maintenanceWakeup waitTimeoutMilliseconds: (500 min: maintenanceIntervalMilliseconds).
    self isRunning ifTrue: [
        self flushCancellations.
        self retryDebugCleanup.
        self sweepProxyCache.
        objectRegistry sweepExpired.
        [ self flushCollectedReferences ] on: Error do: [ :ignored | ].
        now := Time millisecondClockValue.
        (Time milliseconds: now since: lastRenewal) >= maintenanceIntervalMilliseconds ifTrue: [
            [ self renewTrackedReferences ] on: Error do: [ :ignored | ].
            lastRenewal := now ] ] ]
]

{ #category : 'debug sessions' }
PRCConnection >> markRequestRestarted: identifier [
	( Smalltalk includesKey: #PRCRestartedRequests ) ifFalse: [
		Smalltalk at: #PRCRestartedRequests put: Dictionary new ].
	( Smalltalk includesKey: #PRCRestartedLock ) ifFalse: [
		Smalltalk at: #PRCRestartedLock put: Mutex new ].
	^ ( Smalltalk at: #PRCRestartedLock ) critical: [
		( Smalltalk at: #PRCRestartedRequests )
			at: localEndpointId , ':' , identifier printString
			put: true ]
]

{ #category : 'debug sessions' }
PRCConnection >> maxDebugSessions [
	"Bound live sessions so a runaway failure cannot exhaust the image."
	^ 4
]

{ #category : 'accessing' }
PRCConnection >> maxHoldMilliseconds [
	"Longest a failed worker may stay parked, clamping any requested hold.
	Parking costs one worker from the bounded pool, so the timeout is what
	guarantees the pool recovers even if the peer never releases."

	^ 60000
]

{ #category : 'private' }
PRCConnection >> notify: methodName with: parameters [
	"Send a one-way operation without allocating a pending call or waiting for a reply. The peer dispatches it in a handler process and does not return handler errors."
self send: ( PRCNotificationMessage method: methodName parameters: parameters
	depth: scheduler outgoingDepth lane: 'interactive' )

]

{ #category : 'references' }
PRCConnection >> objectAtExportedId: anIdentifier [
	^ stateLock critical: [
		running ifFalse: [ PRCConnectionClosed signal: 'RPC connection closed' ].
		objectRegistry objectAt: anIdentifier ]
]

{ #category : 'private' }
PRCConnection >> objectFor: aValue [
	"Turn a foreign PRCReference into this session’s canonical local proxy. Leave copied values and existing proxies alone; object-level results and paged items use this conversion."
(PRCRemoteObject isProxy: aValue) ifTrue: [ ^ aValue ].
^ (PRCObjectService isInstance: aValue of: PRCReference)
    ifTrue: [ self proxyFor: aValue ] ifFalse: [ aValue ]
]

{ #category : 'accessing' }
PRCConnection >> onClose: aBlock [
	"Replace the single close callback. The server uses it to remove this session from its list. Use addOnClose: to compose cleanup for services without replacing an existing callback."
	onClose := aBlock
]

{ #category : 'debugging' }
PRCConnection >> onDebugStarted: aBlock [
	"Keep worker callers waiting, but release a native callback to display its debugger."

	dispatcher register: 'Debug.started' withSessionDo: [ :parameters :connection |
		| session |
		session := PRCRemoteDebugSession on: parameters connection: connection.
		connection releaseUICallForDebugSession: session.
		aBlock value: session ]
]

{ #category : 'failure handling' }
PRCConnection >> onFailureHeld: aBlock [
	"Run aBlock with a PRCHeldDebugSession every time the peer parks one of its
	 failed handlers on this connection (call:with:timeoutMilliseconds:hold:).
	 The Failure.held notification precedes the failure answer, so the observer
	 holds a working session while the remote worker is parked, possibly before
	 the requesting process has even seen the PRCRemoteError. Only failures the
	 peer raised itself are notified; re-registering replaces the observer."
	dispatcher register: 'Failure.held' withSessionDo: [ :parameters :session |
		aBlock value: (PRCHeldDebugSession forHeldNotification: parameters connection: session) ]
]

{ #category : 'commands' }
PRCConnection >> ownsCommandClass: aClass [

	^ stateLock critical: [
		running and: [
			commandClasses values anySatisfy: [ :each | each == aClass ] ] ]
]

{ #category : 'private' }
PRCConnection >> parkFailure: failureId exception: anError waitMilliseconds: holdMilliseconds [  
	"Register the hold before the failure answer can reach the peer, so
	isHeld and Object.failureRelease never race the reply; notify the peer so
	it learns the hold started. Answer the hold when registered, nil when the
	failure was already evicted. A lost release is impossible because the
	semaphore counts signals that arrive before the wait begins."

	| hold |
	hold := PRCFailureHold failureId: failureId.
	stateLock critical: [
		(failureRegistry includesKey: failureId)
			ifTrue: [ heldFailures at: failureId put: hold ]
			ifFalse: [ hold := nil ] ].
	hold ifNil: [ ^ nil ].
	[ self notify: 'Failure.held' with: (Dictionary newFrom: {
						 ('failureId' -> failureId).
						 ('class' -> anError class name asString).
						 ('message' -> (self failureSummaryFor: anError)).
						 ('waitedMax' -> (holdMilliseconds min: self maxHoldMilliseconds)) }) ]
		on: Error
		do: [ :ignored |  ].
	^ hold
]

{ #category : 'accessing' }
PRCConnection >> pendingCount [
	^ stateLock critical: [ pending size ]
]

{ #category : 'accessing' }
PRCConnection >> prefetchCatalogFor: aFacade [
	"Warm a class catalog in the background. Only local class facades have the catalog protocol; anything else is ignored so nothing is forwarded. One in-flight prefetch per class per connection; failures stay silent."
	| name |
	prefetchEnabled ifFalse: [ ^ self ].
	self isRunning ifFalse: [ ^ self ].
	( PRCRemoteObject localClassOf: aFacade ) == PRCRemoteClass ifFalse: [ ^ self ].
	(aFacade prcReference metadata at: 'anonymousClass' ifAbsent: [ false ])
		ifTrue: [ ^ self ].
	name := aFacade prcRemoteClassName.
	( prefetchLock critical: [
		( prefetching includes: name ) or: [ aFacade prcHasCatalog ] ] )
		ifTrue: [ ^ self ].
	prefetchLock critical: [ prefetching add: name ].
	[ [ [ aFacade prcCatalog. self prefetchEnvironmentBindingsFor: aFacade ] on: Error do: [ :error | nil ] ]
		ensure: [ prefetchLock critical: [ prefetching remove: name ifAbsent: [ ] ] ] ]
		forkAt: Processor userBackgroundPriority
]

{ #category : 'accessing' }
PRCConnection >> prefetchEnabled [
	^ prefetchEnabled == true
]

{ #category : 'accessing' }
PRCConnection >> prefetchEnabled: aBoolean [
	prefetchEnabled := aBoolean == true
]

{ #category : 'accessing' }
PRCConnection >> prefetchEnvironmentBindingsFor: aFacade [
	| key |
	( prefetchEnabled and: [ self isRunning ] ) ifFalse: [ ^ self ].
	key := 'env:' , aFacade prcEnvironmentKey.
	( prefetchLock critical: [ prefetching includes: key ] ) ifTrue: [ ^ self ].
	prefetchLock critical: [ prefetching add: key ].
	[ [ [ self loadEnvironmentBindingsFor: aFacade ] on: Error do: [ :error | nil ] ]
		ensure: [ prefetchLock critical: [ prefetching remove: key ifAbsent: [ ] ] ] ]
		forkAt: Processor userBackgroundPriority
]

{ #category : 'private' }
PRCConnection >> processMessage: message [
	"Frames are envelopes: the wire codecs answer their full value model, so a
	 peer that sends anything else is a protocol violation. The old loop let it
	 die as a MessageNotUnderstood teardown with nothing on the wire; now every
	 such frame (and a duplicated hello) is refused with a named failure frame
	 before the connection closes, so the peer can see why the session died."

	( message respondsTo: #isHello ) ifFalse: [
		^ self rejectHandshake: 'Protocol: message type not understood' ].
	message isHello ifTrue: [
		^ self rejectHandshake: 'Duplicate hello: session already established' ].
	message validateForDispatch.
	message handleIncoming: self
]

{ #category : 'private' }
PRCConnection >> processScheduled: job [
	"Run one admitted job on a bounded worker; the job dispatches itself."

	^ job runFor: self

]

{ #category : 'proxies' }
PRCConnection >> proxyClassFor: aReference [
	"Choose canonical facades from export metadata; compiled blocks keep their ordinary proxy."
	| className kind |

	className := aReference metadata at: 'className' ifAbsent: [ '' ].
	kind := aReference metadata at: 'kind' ifAbsent: [ '' ].
	(kind = 'class' or: [ kind = 'metaclass' ])
		ifTrue: [ ^ PRCRemoteClass ].
	(kind = 'method' or: [ PRCRemoteMethod isMethodClassNamed: className ])
		ifTrue: [ ^ PRCRemoteMethod ].
	(PRCRemoteBlockClosure isBlockClassNamed: className)
		ifTrue: [ ^ PRCRemoteBlockClosure ].
	(PRCRemoteDictionary isDictionaryClassNamed: className)
		ifTrue: [ ^ PRCRemoteDictionary ].
	^ (PRCRemoteCollection isPagingClassNamed: className)
		ifTrue: [ PRCRemoteCollection ]
		ifFalse: [ PRCRemoteObject ]
]

{ #category : 'accessing' }
PRCConnection >> proxyFor: aReference [
	"Track each descriptor even when a canonical proxy already exists: every new publication may advance the generation. A one-slot WeakArray holds the cached proxy weakly while the registry operation remains synchronized. The class of the proxy follows the exported class name: ordered collection targets become paging proxies and class targets become canonical facades."
	| descriptor |
	descriptor := self referenceFor: aReference.
	self validateRemoteReference: descriptor.
	referenceTracker track: descriptor.
	^ stateLock critical: [
		| slot proxy |
		running ifFalse: [ PRCConnectionClosed signal: 'RPC connection closed' ].
		slot := proxiesById at: descriptor identifier ifAbsentPut: [ WeakArray new: 1 ].
		proxy := slot at: 1.
		proxy ifNil: [
			proxy := ( self proxyClassFor: descriptor ) on: self reference: descriptor.
			proxy := self canonicalFacadeFor: proxy.
			slot at: 1 put: proxy ].
		proxy ]
]

{ #category : 'receiving' }
PRCConnection >> readLoop [
	[ [ self isRunning ] whileTrue: [ self processMessage: (frame readFrom: socket) ] ]
		on: Error
		do: [ :error | self closeWithReason: error messageText ]
]

{ #category : 'private' }
PRCConnection >> referenceFor: anObject [
	"Answer the underlying descriptor when anObject is a PRCRemoteObject; otherwise answer the argument unchanged. This does not export a local object or convert one into a proxy."
^ (PRCRemoteObject isProxy: anObject)
    ifTrue: [ anObject prcReference ] ifFalse: [ anObject ]
]

{ #category : 'accessing' }
PRCConnection >> refreshRemoteClassNamed: aName [
	"Explicit refresh for tooling and tests; answers the new catalog or nil when the class was never seen."
	| facade |
	facade := catalogCacheLock critical: [ remoteClasses at: aName asString ifAbsent: [ nil ] ].
	^ facade ifNil: [ nil ] ifNotNil: [ facade prcRefreshCatalog ]
]

{ #category : 'private' }
PRCConnection >> registerDebugSession: aHandle [
	self debugSessions at: aHandle identifier put: aHandle
]

{ #category : 'private' }
PRCConnection >> registerFailure: anError [  
	"Keep a bounded tail of recent handler failures so the peer can resolve
	the real exception lazily. Nothing is exported unless the peer asks."

	^ self registerFailure: anError context: nil
]

{ #category : 'private' }
PRCConnection >> registerFailure: anError context: aContext [  
	"Keep the failure and, when given one, the frozen signaler stack that was
	copied where the failure was raised. Exception and stack are evicted
	together so the peer never resolves an exception without its frames."

	| id |
	id := 'F' , (failureCounter := failureCounter + 1) printString.
	stateLock critical: [
			failureRegistry at: id put: anError.
			aContext ifNotNil: [ failureContexts at: id put: aContext ].
			failureOrder add: id.
			failureOrder size > self failureRegistrySize ifTrue: [
				| evicted |
				evicted := failureOrder removeFirst.
				failureRegistry removeKey: evicted ifAbsent: [ nil ].
				failureContexts removeKey: evicted ifAbsent: [ nil ] ].
			^ id ]
]

{ #category : 'debugging' }
PRCConnection >> registerRemoteDebugSession: aSession [
	"Reject late arrivals after close; never end a session under stateLock."
	| registered |

	registered := stateLock critical: [
		running
			ifTrue: [
				remoteDebugSessions ifNil: [ remoteDebugSessions := OrderedCollection new ].
				(remoteDebugSessions anySatisfy: [ :each | each == aSession ])
					ifFalse: [ remoteDebugSessions add: aSession ].
				true ]
			ifFalse: [ false ] ].
	registered ifFalse: [ aSession markEnded ]
]

{ #category : 'private' }
PRCConnection >> rejectHandshake: reasonString [
	"Close the connection visibly: a failure frame naming the protocol error
	 crosses the socket first, in the codec the session currently speaks, then
	 the normal teardown runs. The write is best-effort: a peer that closed its
	 side first only costs us the frame. A refusal keyed to a fresh identifier
	 never reaches an application caller, so it stays transport noise."

	| refusal |
	refusal := PRCFailureMessage
		id: UUID new asString
		code: 'Protocol'
		message: reasonString
		failureId: nil
		failureOwner: nil.
	[ frame write: refusal to: socket ]
		on: Error
		do: [ :error | nil ].
	self closeWithReason: reasonString
]

{ #category : 'private' }
PRCConnection >> release: aReference timeoutMilliseconds: milliseconds [
	"Explicitly revoke the peer-owned ID and mark all local aliases unusable.
        This is for owned resources whose lifetime must end now; closing a view
        usually just drops its local references and lets GC send Object.drop.
        A second release of an already revoked local ID answers false."
| didRelease descriptor |
descriptor := self referenceFor: aReference.
self validateRemoteReferenceOwnership: descriptor.
(referenceTracker isRevokedId: descriptor identifier) ifTrue: [ ^ false ].
didRelease := self call: 'Object.release' with: (Dictionary newFrom: {
    'session' -> descriptor sessionId. 'owner' -> descriptor ownerId.
    'target' -> descriptor identifier }) timeoutMilliseconds: milliseconds.
referenceTracker revokeId: descriptor identifier.
^ didRelease
]

{ #category : 'references' }
PRCConnection >> releaseExportedId: anIdentifier [
	^ stateLock critical: [
		running ifFalse: [ PRCConnectionClosed signal: 'RPC connection closed' ].
		objectRegistry releaseId: anIdentifier ]
]

{ #category : 'accessing' }
PRCConnection >> releaseHeldFailure: anId [
	"Wake the parked handler kept for this failure ID. Answer true when a
	parked handler was woken; false when nothing was parked (never held,
	already released, or already timed out). The parked worker itself removes
	the registry entry as it resumes unwinding."

	| hold |
	hold := stateLock critical: [ heldFailures at: anId ifAbsent: [ nil ] ].
	^ hold notNil and: [ hold release ]
]

{ #category : 'closing' }
PRCConnection >> releaseProcesses [
	"End the two loops this session forked for itself. Neither one notices a closed
	 socket by itself: a reader parked in Socket>>waitForDataIfClosed: is never woken
	 by destroy, and the maintenance loop can be inside a send to a socket that no
	 longer exists. A live process is a garbage-collection root, so a leftover loop
	 keeps this session, its dispatcher and every class catalog it cached reachable
	 forever. close is also reached from the reader's own error handler, so the
	 process running us is never terminated."

	| current |
	current := Processor activeProcess.
	{
		readerProcess.
		maintenanceProcess } do: [ :each |
		(each notNil and: [ each ~~ current and: [ each isTerminated not ] ]) ifTrue: [ each terminate ] ].
	readerProcess := nil.
	maintenanceProcess := nil
]

{ #category : 'closing' }
PRCConnection >> releaseReadCaches [
	"Drop what this session learned about the peer: its class catalogs, its
	 environment bindings, the things it was prefetching and the failures it parked.
	 None of it can be refreshed or answered once the socket is gone, and releasing
	 it here is what keeps a session that something else still references from
	 holding the peer's whole class catalog alive behind it."

	catalogCacheLock critical: [ remoteClasses removeAll ].
	environmentLock critical: [ environmentBindings removeAll ].
	prefetchLock critical: [ prefetching := Set new ].
	stateLock critical: [
			installedCommands := nil.
			commandClasses ifNotNil: [ commandClasses removeAll ].
			failureRegistry := Dictionary new.
			failureContexts := Dictionary new.
			heldFailures := Dictionary new.
			failureOrder := OrderedCollection new.
			failureCounter := 0 ]
]

{ #category : 'debug sessions' }
PRCConnection >> releaseUICallForDebugSession: aSession [
	"Release native waits on this connection, including parents of a nested failure."
	| calls |

	calls := stateLock critical: [
		| waiting |
		waiting := pending values select: [ :each |
			each isDebug and: [ each releaseOnDebugStart ] ].
		waiting do: [ :each | pending removeKey: each identifier ].
		waiting ].
	calls do: [ :each |
		| failure |
		each retireDeadline.
		failure := PRCRemoteError
			code: 'RemoteDebugStarted'
			message: 'UI operation interrupted; continue in the live remote debugger, then retry the UI operation.'.
		failure remoteSession: aSession.
		each failWith: failure ].
	^ calls notEmpty
]

{ #category : 'announcements' }
PRCConnection >> remoteClassChanged: payload [
	| change className oldName kind |
	( payload isKindOf: Dictionary ) ifFalse: [ ^ self ].
	kind := payload at: 'kind' ifAbsent: [ 'class' ].
	change := payload at: 'change' ifAbsent: [ 'modified' ].
	className := payload at: 'className' ifAbsent: [ nil ].
	kind = 'method' ifTrue: [
		className ifNotNil: [ self invalidateRemoteClassNamed: className ].
		^ self ].
	self invalidateEnvironmentBindings.
	change = 'added' ifTrue: [ ^ self ].
	change = 'renamed' ifTrue: [
		oldName := payload at: 'oldName' ifAbsent: [ nil ].
		oldName ifNotNil: [ self dropRemoteClassNamed: oldName ] ].
	change = 'removed' ifTrue: [
		className ifNotNil: [ self dropRemoteClassNamed: className ] ].
	className ifNotNil: [ self invalidateRemoteClassNamed: className ].
	change = 'modified' ifTrue: [ self invalidateAllClassCatalogs ]
]

{ #category : 'accessing' }
PRCConnection >> remoteClassNamed: aName ifAbsent: aBlock [
	"Answer the canonical local facade for the peer class named aName. The class is asked once, on a miss; afterwards both the requested name and the facade's own name resolve to the same facade. The cache is mutex guarded because invalidation notifications run on worker processes."
	| facade |
	facade := catalogCacheLock critical: [ remoteClasses at: aName ifAbsent: [ nil ] ].
	facade ifNotNil: [ ^ facade ].
	facade := aBlock value.
	facade ifNil: [ ^ nil ].
	facade := self facadeForProxy: facade.
	catalogCacheLock critical: [
		remoteClasses at: aName put: facade.
		remoteClasses at: facade prcRemoteClassName put: facade ].
	self prefetchCatalogFor: facade.
	^ facade
]

{ #category : 'debugging' }
PRCConnection >> remoteDebugSessions [

	^ stateLock critical: [
		(remoteDebugSessions ifNil: [ #() ]) asArray ]
]

{ #category : 'accessing' }
PRCConnection >> remoteEndpointId [ ^ remoteEndpointId
]

{ #category : 'accessing' }
PRCConnection >> remoteEvaluate: aString on: aProxy [
	"Ask the owning image to compile and evaluate source against its real receiver, and turn its answer into a local result (copy value or proxy)."
	| descriptor response |
	descriptor := self referenceFor: aProxy.
	self validateRemoteReference: descriptor.
	response := self call: 'Evaluator.evaluate'
		with: ( Dictionary newFrom: {
			'receiver' -> descriptor. 'source' -> aString } )
		timeoutMilliseconds: 10000.
	( response isArray and: [ response size = 2 ] )
		ifFalse: [ ^ Array with: 'error' with: 'Invalid evaluator response' ].
	^ Array with: response first with: ( self objectFor: response second )
]

{ #category : 'announcements' }
PRCConnection >> remoteMethodChanged: payload [
	| className |
	( payload isKindOf: Dictionary ) ifFalse: [ ^ self ].
	className := payload at: 'className' ifAbsent: [ nil ].
	className ifNil: [ ^ self ].
	self invalidateRemoteClassNamed: className
]

{ #category : 'private' }
PRCConnection >> removeDebugSession: aHandle [
	self debugSessions removeKey: aHandle identifier ifAbsent: [ nil ]
]

{ #category : 'receiving' }
PRCConnection >> removePending: aCall [
	| removed |

	removed := stateLock critical: [
		(pending at: aCall identifier ifAbsent: [ nil ]) == aCall
			ifTrue: [
				pending removeKey: aCall identifier.
				true ]
			ifFalse: [ false ] ].
	removed ifTrue: [ aCall retireDeadline ].
	^ removed
]

{ #category : 'references' }
PRCConnection >> renewExportedIds: identifiers [
	^ stateLock critical: [
		running ifFalse: [ PRCConnectionClosed signal: 'RPC connection closed' ].
		objectRegistry renewIds: identifiers ]
]

{ #category : 'maintenance' }
PRCConnection >> renewTrackedReferences [
	| identifiers |
	identifiers := referenceTracker liveIds.
	1 to: identifiers size by: 1000 do: [ :start |
		| batch response |
		batch := identifiers copyFrom: start to: (start + 999 min: identifiers size).
		response := self call: 'Object.renew' with: (Dictionary newFrom: {
			'ids' -> batch }) timeoutMilliseconds: 3000.
		(response at: 'missing') do: [ :identifier | referenceTracker revokeId: identifier ] ]
]

{ #category : 'private' }
PRCConnection >> request: methodName with: parameters [
	"Allocate a request ID, register a pending completion, and send the raw RPC operation. Answer the pending call without waiting; call:with:timeoutMilliseconds: provides the synchronous API."
	^ self request: methodName with: parameters lane: (self laneFor: methodName)
]

{ #category : 'private' }
PRCConnection >> request: methodName with: parameters hold: holdMilliseconds [
	"Send a request carrying an opt-in hold: if the handler fails, the
	answering image parks its worker inside the failure handler for up to
	holdMilliseconds instead of unwinding, keeping the live stack inspectable
	until Object.failureRelease resumes it."

	^ self request: methodName with: parameters lane: (self laneFor: methodName) hold: holdMilliseconds
]

{ #category : 'sending' }
PRCConnection >> request: methodName with: parameters lane: lane [
	"Use bulk for slow operations; the ordinary object path is interactive."

	^ self request: methodName with: parameters lane: lane hold: nil
]

{ #category : 'private' }
PRCConnection >> request: methodName with: parameters lane: lane hold: holdMilliseconds [
	^ self request: methodName with: parameters lane: lane hold: holdMilliseconds debug: false
]

{ #category : 'private' }
PRCConnection >> request: methodName with: parameters lane: lane hold: holdMilliseconds debug: debug [
	"The frame stays additive: the hold key is nil unless the caller asked the
	 answering image to park its worker on failure. A debug request asks it to
	 keep a live DebugSession instead, so a failure starts a session in its own
	 process. Auto-debug marks top-level interactive calls when enabled."

	| call identifier message effectiveDebug |
	(#( 'interactive' 'bulk' ) includes: lane) ifFalse: [ PRCInvalidParametersError signal: 'Invalid RPC request lane' ].
	(debug == true or: [ debug == false ]) ifFalse: [ PRCMessageError signal: 'Invalid RPC debug flag' ].
	effectiveDebug := debug or: [ self shouldAutoDebugMethod: methodName lane: lane ].
	call := PRCPendingCall new.
	call connection: self.
	call releaseOnDebugStart: ((self respondsTo: #isInBlockingUICallback)
		and: [ self isInBlockingUICallback ]).
	identifier := stateLock critical: [
			              running ifFalse: [ PRCConnectionClosed signal: 'RPC connection closed' ].
			              nextId := nextId + 1.
			              pending at: nextId put: call.
			              nextId ].
	call identifier: identifier.
	call debug: effectiveDebug.
	call autoDebug: (debug == false and: [ effectiveDebug ]).
	message := PRCRequestMessage
		           id: identifier
		           method: methodName
		           parameters: parameters
		           depth: scheduler outgoingDepth
		           lane: lane
		           hold: holdMilliseconds
		           debug: effectiveDebug.
	[ self send: message ]
		on: Error
		do: [ :error |
				self removePending: call.
				call failWith: error.
				error pass ].
	^ call
]

{ #category : 'debug sessions' }
PRCConnection >> retainDebugCleanup: aSession [
	"Keep failed window-close termination owned until the peer confirms it ended."
	| retained |

	retained := stateLock critical: [
		running
			ifTrue: [
				debugCleanup ifNil: [ debugCleanup := OrderedCollection new ].
				(debugCleanup anySatisfy: [ :each | each == aSession ])
					ifFalse: [ debugCleanup add: aSession ].
				true ]
			ifFalse: [ false ] ].
	retained
		ifTrue: [ maintenanceWakeup signal ]
		ifFalse: [ aSession markEnded ]
]

{ #category : 'private' }
PRCConnection >> retryDebugCleanup [
	"Rotate one pending cleanup per pass so an unreachable session cannot starve the rest."
	| session |

	session := stateLock critical: [
		(running and: [ debugCleanup notNil and: [ debugCleanup notEmpty ] ])
			ifTrue: [
				| next |
				next := debugCleanup removeFirst.
				debugCleanup addLast: next.
				next ]
			ifFalse: [ nil ] ].
	session ifNotNil: [ session retryTermination ]
]

{ #category : 'private' }
PRCConnection >> runScheduledNotification: aNotificationMessage [
	[ dispatcher dispatch: aNotificationMessage method with: aNotificationMessage parameters in: self ]
		on: Error do: [ :ignored | ]

]

{ #category : 'private' }
PRCConnection >> runScheduledRequest: aRequestMessage [
	( scheduler isCancelled: aRequestMessage identifier ) ifTrue: [ ^ self ].
	self answerRequest: aRequestMessage identifier
		method: aRequestMessage method
		parameters: aRequestMessage parameters
		hold: aRequestMessage hold
		debug: aRequestMessage debug

]

{ #category : 'private' }
PRCConnection >> send: message [
	"Roll back encoding failures; normalize a failed write after closing the connection."

	sendLock critical: [
		| publications bytes |
		self isRunning ifFalse: [
			PRCConnectionClosed signal: 'RPC connection closed' ].
		publications := Dictionary new.
		[ bytes := frame encodedBytesFor: (referenceCodec encode: message publications: publications) ]
			on: Error
			do: [ :e |
				objectRegistry rollbackPublications: publications.
				e pass ].
		[ frame writeBytes: bytes to: socket ]
			on: Error
			do: [ :e |
				self closeWithReason: e messageText.
				PRCConnectionClosed signal: e messageText ] ]
]

{ #category : 'private' }
PRCConnection >> sendCancellationFor: anIdentifier [
	"Maintenance owns best-effort writes so timeout delivery never waits for a socket."

	stateLock critical: [
		running ifFalse: [ ^ self ].
		pendingCancellations ifNil: [ pendingCancellations := OrderedCollection new ].
		pendingCancellations add: anIdentifier ].
	maintenanceWakeup signal
]

{ #category : 'private' }
PRCConnection >> sendError: message code: code request: identifier [
self send: ( PRCFailureMessage id: identifier code: code message: message failureId: nil failureOwner: nil )

]

{ #category : 'private' }
PRCConnection >> sendFailure: anError request: identifier context: aContext [  

	^ self sendFailure: anError request: identifier context: aContext hold: nil
]

{ #category : 'private' }
PRCConnection >> sendFailure: anError request: identifier context: aContext hold: holdMilliseconds [  
	"Report a handler failure. The wire carries the code, a self-contained
	message, and a failure locator: the exception itself is never sent unless
	the peer resolves remoteError. A failure that is itself a PRCRemoteError
	(a nested call failed somewhere in the chain) propagates the original
	locator and code instead of re-wrapping, so one original error survives
	any number of hops; its stack already lives in the owning image, so only
	failures this image raised can be held here."

	| failureId failureOwner code summary hold |
	(anError isKindOf: PRCRemoteError)
		ifTrue: [
				failureId := anError failureId.
				failureOwner := anError failureOwner.
				code := anError code.
				summary := anError messageText ]
		ifFalse: [
				failureId := self registerFailure: anError context: aContext.
				failureOwner := localEndpointId.
				code := 'HandlerError'.
				summary := self failureSummaryFor: anError ].
	hold := nil.
	(holdMilliseconds isInteger and: [ holdMilliseconds > 0 ]) ifTrue: [
			(failureId notNil and: [ failureOwner = localEndpointId ]) ifTrue: [
					hold := self parkFailure: failureId exception: anError waitMilliseconds: holdMilliseconds ] ].
	[
		self send: ( PRCFailureMessage id: identifier code: code message: summary
			failureId: failureId failureOwner: failureOwner ) ]
		on: Error
		do: [ :ignored |  ].
	hold notNil ifTrue: [
		hold waitTimeoutMilliseconds: (holdMilliseconds min: self maxHoldMilliseconds).
		stateLock critical: [ heldFailures removeKey: failureId ifAbsent: [ nil ] ] ]

]

{ #category : 'accessing' }
PRCConnection >> sessionId [ ^ sessionId
]

{ #category : 'debug sessions' }
PRCConnection >> shouldAutoDebugMethod: methodName lane: lane [
	"Only top-level user-facing proxy sends are auto-debugged: bulk traffic,
	 nested callbacks, debugger commands and internal service calls must keep
	 their normal synchronous behavior."
	self autoDebugFailures ifFalse: [ ^ false ].
	lane = 'interactive' ifFalse: [ ^ false ].
	(self class autoDebuggableMethods includes: methodName) ifFalse: [ ^ false ].
	^ scheduler outgoingDepth = 0
]

{ #category : 'accessing' }
PRCConnection >> snapshotSignalerContextOf: anError [  
	"Answer a detached copy of the failing stack while it is still intact
	(answerRequest: calls this from the failure handler, before unwinding).
	Copy at most failureContextDepthLimit frames; nil when the exception
	carries no signaler context."

	| context boundary |
	context := anError signalerContext.
	context ifNil: [ ^ nil ].
	boundary := context.
	1 to: self failureContextDepthLimit do: [ :ignored |
		boundary := boundary sender ifNil: [ ^ context copyStack ] ].
	^ context copyTo: boundary
]

{ #category : 'initialization' }
PRCConnection >> start [
	"Both peers write hello before reading it. Sorted endpoint IDs form the same
	 session ID at both ends; a version mismatch closes the socket before any
	 application request. Hello itself always travels the initial codec, so the
	 negotiated codec only carries application frames. Every handshake refusal
	 answers with a failure frame first, never a silent hangup."

	| hello |
	[
		hello := self exchangeHello.
		(self validateHelloVersion: hello) ifFalse: [
				| reason |
				reason := 'Incompatible RPC protocol version ' , ( [ hello version printString ]
							 on: Exception
							 do: [ :e | '?' ]) , ' (expected ' , self class protocolVersion printString , ')'.
				self rejectHandshake: reason.
				PRCMessageError signal: reason ].
		remoteEndpointId := hello endpoint.
		(remoteEndpointId isString and: [ remoteEndpointId isEmpty not and: [ remoteEndpointId ~= localEndpointId ] ]) ifFalse: [
			self rejectHandshake: 'Invalid RPC endpoint identity'.
			PRCMessageError signal: 'Invalid RPC endpoint identity' ].
		sessionId := localEndpointId < remoteEndpointId
			             ifTrue: [ localEndpointId , ':' , remoteEndpointId ]
			             ifFalse: [ remoteEndpointId , ':' , localEndpointId ].
		self installNegotiatedCodec: hello.
		referenceCodec := PRCReferenceCodec
			                  session: sessionId
			                  local: localEndpointId
			                  remote: remoteEndpointId
			                  registry: objectRegistry
			                  tracker: referenceTracker.
		running := true.
		timeoutScheduler start.
		scheduler start.
		readerProcess := [ self readLoop ] 
			forkAt: Processor userBackgroundPriority
			named: self className , '-read: ' , socket remotePort printString , ', ' , socket statusString.
		maintenanceProcess := [ self maintenanceLoop ] 
			forkAt: Processor userBackgroundPriority
			named: self className , '-maintenance: ' , socket remotePort printString , ', ' , socket statusString.
		
		self subscribeToRemoteClassChanges.
		self subscribeToRemoteMethodChanges
	]
	on: Error
	do: [ :error |
			self closeWithReason: error messageText.
			error pass ]
]

{ #category : 'private' }
PRCConnection >> startDebugSessionFor: anException request: identifier boundary: aBoundary [
	"Keep the failing execution process alive inside a live session so the peer
	 can inspect, step, restart, return and proceed the real stack. If the same
	 request already has a session (a restarted frame re-signaled), abandon the
	 stale one without killing the process and register a fresh session. Refuse
	 new sessions when the connection already holds the maximum."
	| process handle |
	self debugSessions size >= self maxDebugSessions ifTrue: [ ^ nil ].
	( self debugSessionForRequest: identifier ) ifNotNil: [ :old | old abandon ].
	process := Processor activeProcess.
	handle := PRCDebugSession
		on: self
		request: identifier
		process: process
		context: anException signalerContext
		exception: anException
		boundary: aBoundary.
	self registerDebugSession: handle.
	[ self notify: 'Debug.started' with: handle startedParameters ]
		on: Error do: [ :ignored | nil ].
	process suspend.
	^ handle
]

{ #category : 'announcements' }
PRCConnection >> subscribeToRemoteClassChanges [
	"Ask the peer to mirror this image's class announcements back to us on Classes.changed, so our
	 catalogs for its classes go stale at the right moment and we re-read only what
	 changed. Method announcements travel on their own stream: send
	 subscribeToRemoteMethodChanges when this image also wants those. A peer that
	 does not run the service answers an error, which costs nothing here."

	[ self call: 'Classes.subscribe' with: nil timeoutMilliseconds: 3000 ]
		on: Error
		do: [ :error | nil ]
]

{ #category : 'announcements' }
PRCConnection >> subscribeToRemoteMethodChanges [
	"Ask the peer to mirror its method announcements onto Methods.changed. This is
	 opt-in and separate from subscribeToRemoteClassChanges because a method edit is
	 the commonest edit there is: an image that only browses class definitions does
	 not need every compile its peer makes. Both streams carry a class name, so both
	 invalidate the same catalog entries on this side."

	[ self call: 'Methods.subscribe' with: nil timeoutMilliseconds: 3000 ]
		on: Error
		do: [ :error | nil ]
]

{ #category : 'maintenance' }
PRCConnection >> sweepExpiredExports [
	^ objectRegistry sweepExpired
]

{ #category : 'private' }
PRCConnection >> sweepProxyCache [
^ stateLock critical: [
    | dead |
    dead := proxiesById keys select: [ :identifier | ((proxiesById at: identifier) at: 1) isNil ].
    dead do: [ :identifier | proxiesById removeKey: identifier ].
    dead size ]
]

{ #category : 'accessing' }
PRCConnection >> timeoutScheduler [
	"Older persisted connections acquire the new service lazily."

	timeoutScheduler ifNotNil: [ ^ timeoutScheduler ].
	^ stateLock critical: [
		timeoutScheduler ifNil: [
			timeoutScheduler := PRCTimeoutScheduler new.
			running ifTrue: [ timeoutScheduler start ] ].
		timeoutScheduler ]
]

{ #category : 'validating' }
PRCConnection >> validateHelloVersion: hello [
	"Answer whether hello announces this image''s protocol version. hello arrives
	 before a codec has been chosen, so the answer stays a plain boolean and the
	 handshake failure is the caller's to signal."

	^ hello isNotNil and: [ hello version = self class protocolVersion ]
]

{ #category : 'references' }
PRCConnection >> validateRemoteReference: aReference [
	self validateRemoteReferenceOwnership: aReference.
	(referenceTracker isRevokedId: aReference identifier)
		ifTrue: [ PRCReferenceExpired signal: 'Released or expired RPC reference' ]
]

{ #category : 'validating' }
PRCConnection >> validateRemoteReferenceOwnership: aReference [
	"aReference is a reference decoded from the peer's frame. It is not re-checked
	 for being a reference: an object that does not answer sessionId and ownerId
	 cannot be one, and the message send says so better than a type test. What
	 matters is that the stamps match this session and this peer."

	self isRunning ifFalse: [ 
		PRCConnectionClosed signal: 'RPC connection closed' ].
	aReference sessionId = sessionId ifFalse: [ 
		PRCReferenceInvalid signal: 'Reference belongs to another RPC session' ].
	aReference ownerId = remoteEndpointId ifFalse: [ 
		PRCReferenceInvalid signal: 'Reference is not owned by the peer' ]
]
