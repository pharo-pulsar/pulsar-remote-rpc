"
A descriptor for an exported object: session ID, owner endpoint, integer object ID, metadata and publication generation. It is not itself a proxy. On the receiving side, PRCConnection proxyFor: produces the canonical proxy. When a descriptor returns to its owning image, decoding resolves it to the original object.

Client image, using an explicit service result:
    descriptor := remote call: 'Classes.resolve' with: 'Object' timeoutMilliseconds: 3000.
    classProxy := remote proxyFor: descriptor.
    classProxy name.

Normal Object.invoke arguments and results are wrapped automatically, so callers usually do not see descriptors. Descriptors expire with their session. Metadata is copied and is only a hint, not live reflection.
"
Class {
	#name : 'PRCReference',
	#superclass : 'PRCWireObject',
	#instVars : [
		'sessionId',
		'ownerId',
		'identifier',
		'metadata',
		'generation'
	],
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'instance creation' }
PRCReference class >> metadataFor: anObject [
	"Export metadata drives the proxy class chosen by the reader and the local arity of block proxies. Class exports are tagged so the reader builds a class facade instead of a plain object proxy. Keep this the single source so explicit exports and automatic publications agree. Query only through localClassOf: and never send value-side messages: exported objects may be selector-poor, for example ProtoObject test fixtures."
	| metadata targetClass |
	targetClass := PRCRemoteObject localClassOf: anObject.
	((targetClass == CompiledMethod) or: [ targetClass inheritsFrom: CompiledMethod ])
		ifTrue: [ ^ Dictionary newFrom: { 'className' -> targetClass name asString. 'kind' -> 'method' } ].
	metadata := Dictionary newFrom: { 'className' -> targetClass name asString }.
	targetClass isAnonymous ifTrue: [ metadata at: 'anonymousClass' put: true ].
	( targetClass withAllSuperclasses includes: BlockClosure )
		ifTrue: [ metadata at: 'numArgs' put: anObject numArgs ].
	( ( targetClass == Metaclass ) or: [ targetClass inheritsFrom: Class ] )
		ifTrue: [
			metadata at: 'className' put: anObject name asString.
			anObject isAnonymous ifTrue: [ metadata at: 'anonymousClass' put: true ].
			metadata at: 'kind' put: ( anObject isMeta ifTrue: [ 'metaclass' ] ifFalse: [ 'class' ] ) ].
	^ metadata
]

{ #category : 'instance creation' }
PRCReference class >> session: aSessionId owner: anOwnerId id: anInteger metadata: aDictionary [
	^ self new
		initializeSession: aSessionId owner: anOwnerId id: anInteger metadata: aDictionary
]

{ #category : 'comparing' }
PRCReference >> = another [
	^ (another isKindOf: PRCReference)
		and: [ sessionId = another sessionId
			and: [ ownerId = another ownerId and: [ identifier = another identifier ] ] ]
]

{ #category : 'accessing' }
PRCReference >> asWireMap [
	"Answer the legacy MessagePack wire map. The shape is part of protocol
	 version 11: exactly these six keys."

	^ Dictionary newFrom: {
			  ('$prc' -> 'ref').
			  ('session' -> sessionId).
			  ('owner' -> ownerId).
			  ('id' -> identifier).
			  ('meta' -> metadata).
			  ('generation' -> generation) }
]

{ #category : 'private' }
PRCReference >> asWireValue [
^ self asWireValueWithGeneration: generation
]

{ #category : 'private' }
PRCReference >> asWireValueWithGeneration: anInteger [
^ Dictionary newFrom: {
    '$prc' -> 'ref'. 'session' -> sessionId. 'owner' -> ownerId.
    'id' -> identifier. 'meta' -> metadata. 'generation' -> anInteger }
]

{ #category : 'accessing' }
PRCReference >> copyWithGeneration: anInteger [
	"Answer a copy of this descriptor carrying anInteger as its generation.
	 Encoding a local reference publishes a fresh generation without mutating
	 the descriptor the application still holds."

	| copy |
	copy := self class
		        session: sessionId
		        owner: ownerId
		        id: identifier
		        metadata: metadata.
	copy generation: anInteger.
	^ copy
]

{ #category : 'private' }
PRCReference >> generation [
^ generation
]

{ #category : 'private' }
PRCReference >> generation: anInteger [
generation := anInteger
]

{ #category : 'comparing' }
PRCReference >> hash [
	^ (sessionId hash bitXor: ownerId hash) bitXor: identifier hash
]

{ #category : 'accessing' }
PRCReference >> identifier [ ^ identifier
]

{ #category : 'initialization' }
PRCReference >> initializeSession: aSessionId owner: anOwnerId id: anInteger metadata: aDictionary [
	sessionId := aSessionId.
	ownerId := anOwnerId.
	identifier := anInteger.
	metadata := aDictionary copy.
	generation := 0.
	^ self
]

{ #category : 'accessing' }
PRCReference >> metadata [ ^ metadata copy
]

{ #category : 'wire' }
PRCReference >> observeAbandonedWith: aCodec [
	aCodec observeAbandonedReference: self

]

{ #category : 'accessing' }
PRCReference >> ownerId [ ^ ownerId
]

{ #category : 'accessing' }
PRCReference >> sessionId [ ^ sessionId
]

{ #category : 'wire' }
PRCReference >> wireDecodeWith: aCodec depth: depth [
	^ aCodec decodeReferenceValue: self

]

{ #category : 'wire' }
PRCReference >> wireEncodeWith: aCodec depth: depth publications: publications [
	"A local descriptor publishes a fresh generation into the frame journal;
	 a foreign descriptor keeps its owner generation. The application-side
	 descriptor is never mutated."

	^ aCodec encodeReference: self publications: publications

]

{ #category : 'decoding' }
PRCReference >> wireValidatableValues [
	"Only the metadata dict crosses as container content; the identity fields
	 are validated field-by-field in PRCReferenceCodec."

	^ Array with: metadata
]
