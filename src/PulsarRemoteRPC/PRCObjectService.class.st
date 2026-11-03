"Explicit invocation on objects exported by one session. No implicit traversal of results."
Class {
	#name : #PRCObjectService,
	#superclass : #Object,
	#category : #'PulsarRemoteRPC-References',
	#package : #PulsarRemoteRPC
}

{ #category : #registration }
PRCObjectService class >> installOn: aDispatcher [
	aDispatcher
		register: 'Object.invoke' withSessionDo: [ :parameters :session |
			self invoke: parameters in: session ];
		register: 'Object.release' withSessionDo: [ :parameters :session |
			self release: parameters in: session ];
		register: 'Object.renew' withSessionDo: [ :parameters :session |
			self renew: parameters in: session ]
]

{ #category : #validation }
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

{ #category : #invocation }
PRCObjectService class >> invoke: parameters in: session [
	| target selector arguments result |
	target := session objectAtExportedId: (self targetIdFrom: parameters in: session).
	selector := parameters at: 'selector' ifAbsent: [ nil ].
	arguments := parameters at: 'arguments' ifAbsent: [ nil ].
	(selector isString and: [ selector isEmpty not and: [ arguments isArray ] ])
		ifFalse: [ self error: 'Invalid selector or argument array' ].
	result := target perform: selector asSymbol withArguments: arguments.
	^ self resultFor: result in: session
]

{ #category : #invocation }
PRCObjectService class >> resultFor: result in: session [
	(result isKindOf: PRCRemoteObject) ifTrue: [ ^ result reference ].
	(result isKindOf: PRCReference) ifTrue: [ ^ result ].
	(self isCopyValue: result) ifTrue: [ ^ result ].
	^ session export: result
]

{ #category : #validation }
PRCObjectService class >> isCopyValue: result [
	result ifNil: [ ^ true ].
	(result == true or: [ result == false ]) ifTrue: [ ^ true ].
	(result isInteger or: [ result isKindOf: Float ]) ifTrue: [ ^ true ].
	(result isString or: [ result isSymbol ]) ifTrue: [ ^ true ].
	^ result isKindOf: ByteArray
]

{ #category : #lifecycle }
PRCObjectService class >> release: parameters in: session [
	^ session releaseExportedId: (self targetIdFrom: parameters in: session)
]

{ #category : #lifecycle }
PRCObjectService class >> renew: parameters in: session [
	| identifiers |
	(parameters isKindOf: Dictionary) ifFalse: [ self error: 'Invalid renewal parameters' ].
	identifiers := parameters at: 'ids' ifAbsent: [ nil ].
	(identifiers isArray and: [ identifiers size <= 1000
		and: [ identifiers allSatisfy: [ :identifier | identifier isInteger and: [ identifier > 0 ] ] ] ])
		ifFalse: [ self error: 'Invalid renewal batch' ].
	^ session renewExportedIds: identifiers
]
