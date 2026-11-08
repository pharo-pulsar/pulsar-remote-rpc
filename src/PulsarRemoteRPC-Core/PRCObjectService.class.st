"
The generic target-side object operations installed on every connection. Object.root exposes Smalltalk globals; Object.invoke performs one selector with application arguments; Object.drop and Object.renew maintain exported references, while Object.release explicitly revokes an ID. Results are marked for object-policy transfer without recursively copying their graphs.

Target image:
    server := PRCServer new startOnPort: 9000.

Client image:
    remote := PRCConnection connectTo: '127.0.0.1' port: 9000 dispatcher: PRCDispatcher new.
    (remote environment at: #OrderedCollection) new size.

Copy nil, booleans, supported numeric values, Symbols, Characters, small Strings and exact ByteArrays. Export collections, classes, compiled methods, blocks and other application objects by reference. In particular a CompiledMethod is a ByteArray subclass and must remain an object.
"
Class {
	#name : 'PRCObjectService',
	#superclass : 'Object',
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'private' }
PRCObjectService class >> drop: entries in: session [
(entries isArray and: [ entries size <= 1000 and: [ entries allSatisfy: [ :entry |
    entry isArray and: [ entry size = 2 and: [ entry allSatisfy: [ :number | number isInteger and: [ number > 0 ] ] ] ] ] ] ])
    ifFalse: [ self error: 'Invalid reference-drop batch' ].
^ session dropExportedReferences: entries
]

{ #category : 'rivate\'' }
PRCObjectService class >> failure: parameters in: session [  
	"Hand the peer one exception from its bounded failure tail, plus the
	frozen signaler stack that was captured with it. This is the only path
	that exports handler failures, so it costs references only when the peer
	actually resolves remoteError or remoteContext."
	| id failure context result |
	
	id := parameters isDictionary
		ifTrue: [ parameters at: 'id' ifAbsent: [ nil ] ]
		ifFalse: [ nil ].
	failure := session failureAt: id.
	failure ifNil: [ self error: 'Failure information expired' ].
	result := Dictionary newFrom: { ('exception' -> (self resultFor: failure in: session)) }.
	result at: 'held' put: (session isHoldingFailure: id).
	context := session failureContextAt: id.
	context ifNotNil: [ result at: 'context' put: (self resultFor: context in: session) ].
	
	^ result
]

{ #category : 'rivate\'' }
PRCObjectService class >> failureRelease: parameters in: session [  
	"Wake the parked handler kept for this failure ID on this connection.
	The parked worker resumes normal unwinding; this is not a debugger step.
	Answers false when nothing was parked."

	| id |
	id := parameters isDictionary
		ifTrue: [ parameters at: 'id' ifAbsent: [ nil ] ]
		ifFalse: [ nil ].
	(id isString and: [ id isEmpty not ])
		ifFalse: [ self error: 'Expected a failure ID string' ].
	^ session releaseHeldFailure: id
]

{ #category : 'private' }
PRCObjectService class >> installOn: aDispatcher [

	aDispatcher
		register: 'Object.root' withSessionDo: [ :ignored :session | self resultFor: Smalltalk globals in: session ];
		register: 'Object.invoke' withSessionDo: [ :parameters :session | self invoke: parameters in: session ];
		register: 'Object.error' withSessionDo: [ :parameters :session | self failure: parameters in: session ];
		register: 'Object.failureRelease' withSessionDo: [ :parameters :session | self failureRelease: parameters in: session ];
		register: 'Object.release' withSessionDo: [ :parameters :session | self release: parameters in: session ];
		register: 'Object.drop' withSessionDo: [ :entries :session | self drop: entries in: session ];
		register: 'Object.renew' withSessionDo: [ :parameters :session | self renew: parameters in: session ]
]

{ #category : 'private' }
PRCObjectService class >> invoke: parameters in: session [
	"Parameters were decoded on the reader, so the receiver is already the actual owner object. Convert foreign argument descriptors to proxies and perform with Object implementation to avoid a proxy selector collision."
| target selector arguments |
target := parameters at: 'receiver'.
selector := parameters at: 'selector'.
arguments := parameters at: 'arguments'.
(selector isString and: [ selector isEmpty not and: [ arguments isArray ] ])
    ifFalse: [ self error: 'Invalid selector or argument array' ].
arguments := arguments collect: [ :each | session objectFor: each ].
^ self resultFor: ((Object >> #perform:withArguments:)
        valueWithReceiver: target arguments: { selector asSymbol. arguments }) in: session
]

{ #category : 'private' }
PRCObjectService class >> isCopyValue: result [
	"Limit copies to small, supported values. Require exact ByteArray to keep CompiledMethod and other ByteArray subclasses as remote objects."
result ifNil: [ ^ true ].
(result == true or: [ result == false ]) ifTrue: [ ^ true ].
(self isInstance: result of: Integer) ifTrue: [
    ^ result between: -9223372036854775808 and: 18446744073709551615 ].
((self isInstance: result of: Float) or: [ self isInstance: result of: Character ]) ifTrue: [ ^ true ].
(self isInstance: result of: String) ifTrue: [ ^ result utf8Encoded size <= self maxCopyBytes ].
^ (PRCRemoteObject localClassOf: result) == ByteArray and: [ result size <= self maxCopyBytes ]
]

{ #category : 'private' }
PRCObjectService class >> isInstance: anObject of: aClass [
| actualClass |
actualClass := PRCRemoteObject localClassOf: anObject.
^ actualClass == aClass or: [ actualClass inheritsFrom: aClass ]
]

{ #category : 'private' }
PRCObjectService class >> maxCopyBytes [
^ 262144
]

{ #category : 'lifecycle' }
PRCObjectService class >> release: parameters in: session [
	^ session releaseExportedId: (self targetIdFrom: parameters in: session)
]

{ #category : 'lifecycle' }
PRCObjectService class >> renew: parameters in: session [
	| identifiers |
	(parameters isKindOf: Dictionary) ifFalse: [ self error: 'Invalid renewal parameters' ].
	identifiers := parameters at: 'ids' ifAbsent: [ nil ].
	(identifiers isArray and: [ identifiers size <= 1000
		and: [ identifiers allSatisfy: [ :identifier | identifier isInteger and: [ identifier > 0 ] ] ] ])
		ifFalse: [ self error: 'Invalid renewal batch' ].
	^ session renewExportedIds: identifiers
]

{ #category : 'private' }
PRCObjectService class >> resultFor: result in: session [
^ PRCValueTransfer on: result
]

{ #category : 'validation' }
PRCObjectService class >> targetIdFrom: parameters in: session [
	| identifier |
	(parameters isKindOf: Dictionary) ifFalse: [ self error: 'Invalid object operation parameters' ].
	((parameters at: 'session' ifAbsent: [ nil ]) = session sessionId
		and: [ (parameters at: 'owner' ifAbsent: [ nil ]) = session localEndpointId ])
		ifFalse: [ self error: 'Object reference belongs to another session or owner' ].
	identifier := parameters at: 'target' ifAbsent: [ nil ].
	(identifier isInteger and: [ identifier > 0 ])
		ifFalse: [ self error: 'Invalid object reference id' ].
	^ identifier
]
