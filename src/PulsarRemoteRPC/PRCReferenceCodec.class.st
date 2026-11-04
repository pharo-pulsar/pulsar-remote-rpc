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


{ #category : #'private' }
PRCReferenceCodec >> encode: aValue publications: publications [
^ self encode: aValue depth: 0 publications: publications
]

{ #category : #'private' }
PRCReferenceCodec >> encode: aValue depth: depth publications: publications [
depth >= 64 ifTrue: [ self error: 'RPC nesting limit exceeded' ].
(PRCRemoteObject isProxy: aValue) ifTrue: [
    ^ self encode: aValue prcReference depth: depth publications: publications ].
(PRCObjectService isInstance: aValue of: PRCValueTransfer) ifTrue: [
    ^ self encodeObject: aValue value depth: depth publications: publications ].
(PRCObjectService isInstance: aValue of: PRCReference) ifTrue: [
    | generation |
    self validate: aValue.
    generation := aValue ownerId = localEndpointId
        ifTrue: [ registry publishId: aValue identifier into: publications ]
        ifFalse: [ aValue generation ].
    ^ aValue asWireValueWithGeneration: generation ].
(aValue isKindOf: Dictionary) ifTrue: [
    (aValue includesKey: '$prc') ifTrue: [ self error: 'Reserved RPC map key' ].
    ^ aValue collect: [ :item | self encode: item depth: depth + 1 publications: publications ] ].
((aValue isKindOf: Array) or: [ aValue isKindOf: OrderedCollection ]) ifTrue: [
    ^ aValue collect: [ :item | self encode: item depth: depth + 1 publications: publications ] ].
^ aValue
]

{ #category : #'private' }
PRCReferenceCodec >> encodeObject: anObject depth: depth publications: publications [
| identifier reference |
((PRCRemoteObject isProxy: anObject) or: [ PRCObjectService isInstance: anObject of: PRCReference ])
    ifTrue: [ ^ self encode: anObject depth: depth publications: publications ].
(PRCObjectService isCopyValue: anObject) ifTrue: [ ^ anObject ].
identifier := registry automaticIdFor: anObject.
reference := PRCReference session: sessionId owner: localEndpointId id: identifier
    metadata: (Dictionary newFrom: { 'className' -> (PRCRemoteObject localClassOf: anObject) name asString }).
^ self encode: reference depth: depth publications: publications
]

{ #category : #'private' }
PRCReferenceCodec >> decode: aValue [
^ [ self decode: aValue depth: 0 ] on: Error do: [ :error |
    "Even an unused suffix after a bad owner reference contains exports to release."
    self observeAbandonedReferencesIn: aValue.
    error pass ]
]

{ #category : #private }
PRCReferenceCodec >> observeAbandonedReferencesIn: aValue [
(aValue isKindOf: Dictionary) ifTrue: [
    (aValue includesKey: '$prc') ifTrue: [
        (aValue at: 'owner' ifAbsent: [ nil ]) = remoteEndpointId ifTrue: [
            [ self decodeReference: aValue ] on: Error do: [ :ignored | ] ].
        ^ self ].
    aValue valuesDo: [ :each | self observeAbandonedReferencesIn: each ].
    ^ self ].
aValue isArray ifTrue: [ aValue do: [ :each | self observeAbandonedReferencesIn: each ] ]
]

{ #category : #'private' }
PRCReferenceCodec >> decode: aValue depth: depth [
depth >= 64 ifTrue: [ self error: 'RPC nesting limit exceeded' ].
(aValue isKindOf: Dictionary) ifTrue: [
    (aValue includesKey: '$prc') ifTrue: [ ^ self decodeReference: aValue ].
    ^ aValue collect: [ :item | self decode: item depth: depth + 1 ] ].
(aValue isKindOf: Array) ifTrue: [
    ^ aValue collect: [ :item | self decode: item depth: depth + 1 ] ].
^ aValue
]

{ #category : #'private' }
PRCReferenceCodec >> decodeReference: aDictionary [
| owner identifier metadata reference generation |
(aDictionary size = 6 and: [ (aDictionary at: '$prc') = 'ref'
    and: [ (aDictionary at: 'session' ifAbsent: [ nil ]) = sessionId ] ])
    ifFalse: [ self error: 'Invalid or foreign RPC reference' ].
owner := aDictionary at: 'owner'.
identifier := aDictionary at: 'id'.
metadata := aDictionary at: 'meta'.
generation := aDictionary at: 'generation'.
(owner isString and: [ identifier isInteger and: [ identifier > 0
    and: [ (metadata isKindOf: Dictionary) and: [ generation isInteger and: [ generation > 0 ] ] ] ] ])
    ifFalse: [ self error: 'Invalid RPC reference fields' ].
owner = localEndpointId ifTrue: [ ^ registry objectAt: identifier ].
owner = remoteEndpointId ifFalse: [ self error: 'Unknown RPC reference owner' ].
reference := PRCReference session: sessionId owner: owner id: identifier metadata: metadata.
reference generation: generation.
tracker ifNotNil: [ tracker track: reference ].
^ reference
]

{ #category : #'private' }
PRCReferenceCodec >> validate: aReference [
aReference sessionId = sessionId ifFalse: [ self error: 'Reference belongs to another RPC session' ].
aReference ownerId = localEndpointId ifTrue: [ registry objectAt: aReference identifier. ^ self ].
aReference ownerId = remoteEndpointId ifFalse: [ self error: 'Unknown RPC reference owner' ].
(tracker notNil and: [ tracker isRevokedId: aReference identifier ])
    ifTrue: [ self error: 'Released or expired RPC reference' ]
]
