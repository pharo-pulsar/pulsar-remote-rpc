"One persistent, bidirectional RPC session. The reader never runs handlers."
Class {
	#name : #PRCConnection,
	#superclass : #Object,
	#instVars : [ 'socket', 'frame', 'dispatcher', 'sendLock', 'stateLock', 'pending', 'nextId', 'running', 'readerProcess', 'onClose', 'localEndpointId', 'remoteEndpointId', 'sessionId', 'objectRegistry', 'referenceCodec', 'referenceTracker', 'maintenanceProcess', 'maintenanceWakeup', 'maintenanceIntervalMilliseconds' ],
	#category : #'PulsarRemoteRPC-Session',
	#package : #PulsarRemoteRPC
}

{ #category : #'instance creation' }
PRCConnection class >> connectTo: host port: port dispatcher: aDispatcher [
	| socket connection |
	(#('127.0.0.1' 'localhost') includes: host) ifFalse: [ self error: 'RPC permits loopback connections only' ].
	socket := Socket newTCP: SocketAddressInformation addressFamilyINET4.
	[ socket connectTo: (NetNameResolver addressForName: host) port: port.
		connection := self onSocket: socket dispatcher: aDispatcher.
		connection start.
		^ connection ] on: Error do: [ :error | socket destroy. error pass ]
]

{ #category : #'instance creation' }
PRCConnection class >> onSocket: aSocket dispatcher: aDispatcher [
	^ self new initializeOnSocket: aSocket dispatcher: aDispatcher
]

{ #category : #initialization }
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
	maintenanceWakeup := Semaphore new.
	maintenanceIntervalMilliseconds := 15000.
	PRCObjectService installOn: dispatcher.
	PRCCollectionService installOn: dispatcher.
	running := false.
	^ self
]

{ #category : #initialization }
PRCConnection >> start [
	| hello |
	"Both peers write first, then read; neither peer waits for an application request."
	hello := Dictionary newFrom: {
		'kind' -> 'hello'. 'version' -> 3. 'endpoint' -> localEndpointId }.
	[ frame write: hello to: socket.
		hello := frame readFrom: socket timeoutSeconds: 5.
		((hello isKindOf: Dictionary) and: [ (hello at: 'kind' ifAbsent: [ nil ]) = 'hello'
			and: [ (hello at: 'version' ifAbsent: [ nil ]) = 3 ] ])
			ifFalse: [ self error: 'Incompatible RPC protocol version' ].
		remoteEndpointId := hello at: 'endpoint' ifAbsent: [ self error: 'Missing RPC endpoint identity' ].
		(remoteEndpointId isString and: [ remoteEndpointId isEmpty not
			and: [ remoteEndpointId ~= localEndpointId ] ])
			ifFalse: [ self error: 'Invalid RPC endpoint identity' ].
		sessionId := localEndpointId < remoteEndpointId
			ifTrue: [ localEndpointId , ':' , remoteEndpointId ]
			ifFalse: [ remoteEndpointId , ':' , localEndpointId ].
		referenceCodec := PRCReferenceCodec
			session: sessionId local: localEndpointId remote: remoteEndpointId
			registry: objectRegistry tracker: referenceTracker.
		running := true.
		readerProcess := [ self readLoop ] forkAt: Processor userBackgroundPriority.
		maintenanceProcess := [ self maintenanceLoop ] forkAt: Processor userBackgroundPriority.
		^ self ] on: Error do: [ :error | socket destroy. error pass ]
]

{ #category : #accessing }
PRCConnection >> dispatcher [
	^ dispatcher
]

{ #category : #accessing }
PRCConnection >> isRunning [
	^ stateLock critical: [ running ]
]

{ #category : #accessing }
PRCConnection >> pendingCount [
	^ stateLock critical: [ pending size ]
]

{ #category : #accessing }
PRCConnection >> sessionId [ ^ sessionId ]

{ #category : #accessing }
PRCConnection >> localEndpointId [ ^ localEndpointId ]

{ #category : #accessing }
PRCConnection >> remoteEndpointId [ ^ remoteEndpointId ]

{ #category : #accessing }
PRCConnection >> exportedCount [ ^ objectRegistry size ]

{ #category : #accessing }
PRCConnection >> leaseMilliseconds: anInteger [
	objectRegistry leaseMilliseconds: anInteger
]

{ #category : #accessing }
PRCConnection >> leaseClock: aBlock [
	objectRegistry clock: aBlock
]

{ #category : #accessing }
PRCConnection >> maintenanceIntervalMilliseconds: anInteger [
	(anInteger isInteger and: [ anInteger between: 10 and: 60000 ])
		ifFalse: [ self error: 'Invalid RPC maintenance interval' ].
	maintenanceIntervalMilliseconds := anInteger.
	maintenanceWakeup signal
]

{ #category : #references }
PRCConnection >> export: anObject [
	| identifier |
	identifier := stateLock critical: [
		running ifFalse: [ self error: 'RPC connection closed' ].
		objectRegistry idFor: anObject ].
	^ PRCReference
		session: sessionId owner: localEndpointId id: identifier
		metadata: (Dictionary newFrom: { 'className' -> anObject class name asString })
]

{ #category : #references }
PRCConnection >> objectAtExportedId: anIdentifier [
	^ stateLock critical: [
		running ifFalse: [ self error: 'RPC connection closed' ].
		objectRegistry objectAt: anIdentifier ]
]

{ #category : #references }
PRCConnection >> releaseExportedId: anIdentifier [
	^ stateLock critical: [
		running ifFalse: [ self error: 'RPC connection closed' ].
		objectRegistry releaseId: anIdentifier ]
]

{ #category : #references }
PRCConnection >> renewExportedIds: identifiers [
	^ stateLock critical: [
		running ifFalse: [ self error: 'RPC connection closed' ].
		objectRegistry renewIds: identifiers ]
]

{ #category : #references }
PRCConnection >> proxyFor: aReference [
	self validateRemoteReference: aReference.
	referenceTracker track: aReference.
	^ PRCRemoteObject on: self reference: aReference
]

{ #category : #references }
PRCConnection >> collectionFor: aReference [
	self validateRemoteReference: aReference.
	referenceTracker track: aReference.
	^ PRCRemoteCollection on: self reference: aReference
]

{ #category : #references }
PRCConnection >> validateRemoteReference: aReference [
	self validateRemoteReferenceOwnership: aReference.
	(referenceTracker isRevokedId: aReference identifier)
		ifTrue: [ self error: 'Released or expired RPC reference' ]
]

{ #category : #references }
PRCConnection >> validateRemoteReferenceOwnership: aReference [
	(aReference isKindOf: PRCReference) ifFalse: [ self error: 'Expected an RPC reference' ].
	self isRunning ifFalse: [ self error: 'RPC connection closed' ].
	aReference sessionId = sessionId ifFalse: [ self error: 'Reference belongs to another RPC session' ].
	aReference ownerId = remoteEndpointId ifFalse: [ self error: 'Reference is not owned by the peer' ]
]

{ #category : #references }
PRCConnection >> release: aReference timeoutMilliseconds: milliseconds [
	| didRelease |
	self validateRemoteReferenceOwnership: aReference.
	(referenceTracker isRevokedId: aReference identifier) ifTrue: [ ^ false ].
	didRelease := self call: 'Object.release' with: (Dictionary newFrom: {
		'session' -> aReference sessionId. 'owner' -> aReference ownerId.
		'target' -> aReference identifier }) timeoutMilliseconds: milliseconds.
	referenceTracker revokeId: aReference identifier.
	^ didRelease
]

{ #category : #maintenance }
PRCConnection >> maintenanceLoop [
	[ self isRunning ] whileTrue: [
		maintenanceWakeup waitTimeoutMilliseconds: maintenanceIntervalMilliseconds.
		self isRunning ifTrue: [
			objectRegistry sweepExpired.
			[ self renewTrackedReferences ] on: Error do: [ :ignored | ] ] ]
]

{ #category : #maintenance }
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

{ #category : #maintenance }
PRCConnection >> sweepExpiredExports [
	^ objectRegistry sweepExpired
]

{ #category : #accessing }
PRCConnection >> onClose: aBlock [
	onClose := aBlock
]

{ #category : #accessing }
PRCConnection >> addOnClose: aBlock [
	| alreadyClosed previous |
	alreadyClosed := stateLock critical: [
		running ifFalse: [ true ] ifTrue: [
			previous := onClose.
			onClose := previous ifNil: [ aBlock ] ifNotNil: [
				[ previous value. aBlock value ] ].
			false ] ].
	alreadyClosed ifTrue: [ aBlock value ]
]

{ #category : #sending }
PRCConnection >> request: methodName with: parameters [
	| call identifier message bytes |
	call := PRCPendingCall new.
	identifier := stateLock critical: [
		running ifFalse: [ self error: 'RPC connection closed' ].
		nextId := nextId + 1.
		nextId ].
	call identifier: identifier.
	message := Dictionary newFrom: {
		't' -> 0. 'id' -> identifier. 'm' -> methodName.
		'p' -> (referenceCodec encode: parameters) }.
	bytes := frame encodedBytesFor: message.
	stateLock critical: [
		running ifFalse: [ self error: 'RPC connection closed' ].
		pending at: identifier put: call ].
	[ self sendBytes: bytes ] on: Error do: [ :error |
		stateLock critical: [ pending removeKey: identifier ifAbsent: [ ] ].
		call failWith: error messageText.
		self closeWithReason: error messageText ].
	^ call
]

{ #category : #sending }
PRCConnection >> call: methodName with: parameters timeoutMilliseconds: milliseconds [
	| call |
	call := self request: methodName with: parameters.
	^ [ call waitForMilliseconds: milliseconds ] on: Error do: [ :error |
		self removePending: call.
		error pass ]
]

{ #category : #sending }
PRCConnection >> notify: methodName with: parameters [
	self send: (Dictionary newFrom: {
		't' -> 2. 'm' -> methodName. 'p' -> (referenceCodec encode: parameters) })
]

{ #category : #sending }
PRCConnection >> send: message [
	self sendBytes: (frame encodedBytesFor: message)
]

{ #category : #sending }
PRCConnection >> sendBytes: bytes [
	sendLock critical: [ frame writeBytes: bytes to: socket ]
]

{ #category : #receiving }
PRCConnection >> readLoop [
	[ [ self isRunning ] whileTrue: [ self processMessage: (frame readFrom: socket) ] ]
		on: Error do: [ :error | self closeWithReason: error messageText ]
]

{ #category : #receiving }
PRCConnection >> processMessage: message [
	| kind identifier method parameters call error result |
	(message isKindOf: Dictionary) ifFalse: [ self error: 'Invalid RPC envelope' ].
	kind := message at: 't' ifAbsent: [ self error: 'Missing message type' ].
	kind = 1 ifTrue: [
		identifier := message at: 'id' ifAbsent: [ self error: 'Missing response id' ].
		call := stateLock critical: [ pending removeKey: identifier ifAbsent: [ nil ] ].
		call ifNil: [ ^ self ]. "Late response after timeout."
		(message at: 'ok' ifAbsent: [ false ])
			ifTrue: [
				[ result := referenceCodec decode: (message at: 'r' ifAbsent: [ nil ]).
					call completeWith: result ]
					on: Error do: [ :decodeError |
						call failWith: 'ResponseDecoding: ', decodeError messageText ] ]
			ifFalse: [
				error := message at: 'e' ifAbsent: [ Dictionary new ].
				call failWith: ((error at: 'code' ifAbsent: [ 'RemoteError' ]), ': ', (error at: 'message' ifAbsent: [ 'Unknown error' ])) ].
		^ self ].
	((kind = 0) or: [ kind = 2 ]) ifFalse: [ self error: 'Invalid RPC message type' ].
	method := message at: 'm' ifAbsent: [ self error: 'Missing RPC method' ].
	method isString ifFalse: [ self error: 'Invalid RPC method name' ].
	parameters := message at: 'p' ifAbsent: [ nil ].
	kind = 2 ifTrue: [ [ [ dispatcher
		dispatch: method with: (referenceCodec decode: parameters) in: self ]
		on: Error do: [ :ignored | ] ] forkAt: Processor userBackgroundPriority. ^ self ].
	identifier := message at: 'id' ifAbsent: [ self error: 'Missing request id' ].
	[ self answerRequest: identifier method: method parameters: parameters ] forkAt: Processor userBackgroundPriority
]

{ #category : #receiving }
PRCConnection >> answerRequest: identifier method: method parameters: parameters [
	| response bytes |
	response := [
		Dictionary newFrom: { 't' -> 1. 'id' -> identifier. 'ok' -> true.
			'r' -> (referenceCodec encode: (dispatcher
				dispatch: method with: (referenceCodec decode: parameters) in: self)) } ]
		on: Error do: [ :error |
			Dictionary newFrom: { 't' -> 1. 'id' -> identifier. 'ok' -> false.
				'e' -> (Dictionary newFrom: { 'code' -> 'HandlerError'. 'message' -> error messageText }) } ].
	bytes := [ frame encodedBytesFor: response ] on: Error do: [ :error |
		frame encodedBytesFor: (Dictionary newFrom: {
			't' -> 1. 'id' -> identifier. 'ok' -> false.
			'e' -> (Dictionary newFrom: { 'code' -> 'ResultEncoding'. 'message' -> 'Result cannot be encoded within the frame limit' }) }) ].
	[ self sendBytes: bytes ] on: Error do: [ :error | self closeWithReason: error messageText ]
]

{ #category : #receiving }
PRCConnection >> removePending: aCall [
	stateLock critical: [
		(pending at: aCall identifier ifAbsent: [ nil ]) == aCall
			ifTrue: [ pending removeKey: aCall identifier ] ]
]

{ #category : #lifecycle }
PRCConnection >> close [
	self closeWithReason: 'RPC connection closed'
]

{ #category : #lifecycle }
PRCConnection >> closeWithReason: reason [
	| outstanding wasOpen |
	outstanding := stateLock critical: [
		| values |
		wasOpen := running.
		running := false.
		values := pending values asArray.
		pending removeAll.
		objectRegistry clear.
		referenceTracker clear.
		values ].
	socket destroy.
	maintenanceWakeup signal.
	outstanding do: [ :call | call failWith: reason ].
	wasOpen ifTrue: [ onClose ifNotNil: [ onClose value ] ]
]
