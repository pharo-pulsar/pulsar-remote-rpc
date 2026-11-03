"Translate explicit references at the session boundary; the MessagePack codec stays value-only."
Class {
	#name : #PRCReferenceCodec,
	#superclass : #Object,
	#instVars : [ 'sessionId', 'localEndpointId', 'remoteEndpointId', 'registry', 'tracker' ],
	#category : #'PulsarRemoteRPC-References',
	#package : #PulsarRemoteRPC
}

{ #category : #'instance creation' }
PRCReferenceCodec class >> session: aSessionId local: aLocalId remote: aRemoteId registry: aRegistry [
	^ self new
		initializeSession: aSessionId local: aLocalId remote: aRemoteId registry: aRegistry
]

{ #category : #'instance creation' }
PRCReferenceCodec class >> session: aSessionId local: aLocalId remote: aRemoteId registry: aRegistry tracker: aTracker [
	^ (self session: aSessionId local: aLocalId remote: aRemoteId registry: aRegistry)
		tracker: aTracker;
		yourself
]

{ #category : #initialization }
PRCReferenceCodec >> initializeSession: aSessionId local: aLocalId remote: aRemoteId registry: aRegistry [
	sessionId := aSessionId.
	localEndpointId := aLocalId.
	remoteEndpointId := aRemoteId.
	registry := aRegistry.
	^ self
]

{ #category : #initialization }
PRCReferenceCodec >> tracker: aTracker [
	tracker := aTracker
]

{ #category : #encoding }
PRCReferenceCodec >> encode: aValue [
	^ self encode: aValue depth: 0
]

{ #category : #encoding }
PRCReferenceCodec >> encode: aValue depth: depth [
	depth >= 64 ifTrue: [ self error: 'RPC nesting limit exceeded' ].
	(aValue isKindOf: PRCRemoteObject) ifTrue: [
		^ self encode: aValue reference depth: depth ].
	(aValue isKindOf: PRCReference) ifTrue: [
		self validate: aValue.
		^ aValue asWireValue ].
	(aValue isKindOf: Dictionary) ifTrue: [
		(aValue includesKey: '$prc') ifTrue: [ self error: 'Reserved RPC map key' ].
		^ aValue collect: [ :item | self encode: item depth: depth + 1 ] ].
	((aValue isKindOf: Array) or: [ aValue isKindOf: OrderedCollection ]) ifTrue: [
		^ aValue collect: [ :item | self encode: item depth: depth + 1 ] ].
	^ aValue
]

{ #category : #decoding }
PRCReferenceCodec >> decode: aValue [
	^ self decode: aValue depth: 0
]

{ #category : #decoding }
PRCReferenceCodec >> decode: aValue depth: depth [
	depth >= 64 ifTrue: [ self error: 'RPC nesting limit exceeded' ].
	(aValue isKindOf: Dictionary) ifTrue: [
		(aValue includesKey: '$prc') ifTrue: [ ^ self decodeReference: aValue ].
		^ aValue collect: [ :item | self decode: item depth: depth + 1 ] ].
	(aValue isKindOf: Array) ifTrue: [
		^ aValue collect: [ :item | self decode: item depth: depth + 1 ] ].
	^ aValue
]

{ #category : #decoding }
PRCReferenceCodec >> decodeReference: aDictionary [
	| owner identifier metadata reference |
	(aDictionary size = 5
		and: [ (aDictionary at: '$prc') = 'ref'
		and: [ (aDictionary at: 'session' ifAbsent: [ nil ]) = sessionId ] ])
		ifFalse: [ self error: 'Invalid or foreign RPC reference' ].
	owner := aDictionary at: 'owner' ifAbsent: [ self error: 'Missing reference owner' ].
	identifier := aDictionary at: 'id' ifAbsent: [ self error: 'Missing reference id' ].
	metadata := aDictionary at: 'meta' ifAbsent: [ self error: 'Missing reference metadata' ].
	(owner isString and: [ identifier isInteger and: [ identifier > 0
		and: [ metadata isKindOf: Dictionary ] ] ])
		ifFalse: [ self error: 'Invalid RPC reference fields' ].
	owner = localEndpointId ifTrue: [ ^ registry objectAt: identifier ].
	owner = remoteEndpointId ifFalse: [ self error: 'Unknown RPC reference owner' ].
	reference := PRCReference
		session: sessionId owner: owner id: identifier metadata: metadata.
	tracker ifNotNil: [ tracker track: reference ].
	^ reference
]

{ #category : #validation }
PRCReferenceCodec >> validate: aReference [
	aReference sessionId = sessionId ifFalse: [ self error: 'Reference belongs to another RPC session' ].
	aReference ownerId = localEndpointId ifTrue: [
		registry objectAt: aReference identifier.
		^ self ].
	aReference ownerId = remoteEndpointId ifFalse: [ self error: 'Unknown RPC reference owner' ].
	(tracker notNil and: [ tracker isRevokedId: aReference identifier ])
		ifTrue: [ self error: 'Released or expired RPC reference' ]
]
