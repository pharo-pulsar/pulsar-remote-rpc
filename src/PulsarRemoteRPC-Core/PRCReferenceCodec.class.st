"
Translate between PRCReference objects, tagged wire maps, and ordinary application values at one session boundary. Outgoing PRCValueTransfer markers apply the copy-versus-reference policy; a proxy sent to its owner becomes the original object. Incoming foreign references remain descriptors until the connection turns an object result into its canonical proxy.

The connection calls encode:publications: while building a frame and rolls back the publication journal if encoding fails. Decode happens in the reader process before dispatch: an owner reference becomes a strongly held local receiver before a later Object.drop can overtake it. Track all received descriptors weakly, including the unused tail of a malformed message, so their owner can eventually release them.

"
Class {
	#name : 'PRCReferenceCodec',
	#superclass : 'Object',
	#instVars : [
		'sessionId',
		'localEndpointId',
		'remoteEndpointId',
		'registry',
		'tracker'
	],
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : '\'instance creation\'' }
PRCReferenceCodec class >> session: aSessionId local: aLocalId remote: aRemoteId registry: aRegistry [

	^ self new
		initializeSession: aSessionId local: aLocalId remote: aRemoteId registry: aRegistry
]

{ #category : '\'instance creation\'' }
PRCReferenceCodec class >> session: aSessionId local: aLocalId remote: aRemoteId registry: aRegistry tracker: aTracker [

	^ (self session: aSessionId local: aLocalId remote: aRemoteId registry: aRegistry)
		tracker: aTracker;
		yourself
]

{ #category : '\'private\'' }
PRCReferenceCodec >> decode: aValue [

	"If decoding fails midway, walk the raw remainder and weakly observe any valid foreign descriptors. Otherwise a later exported object in a rejected message could remain pinned forever."
^ [ self decode: aValue depth: 0 ] on: Error do: [ :error |
    "Even an unused suffix after a bad owner reference contains exports to release."
    self observeAbandonedReferencesIn: aValue.
    error pass ]
]

{ #category : '\'private\'' }
PRCReferenceCodec >> decode: aValue depth: depth [
	"Wire codecs answer PRCReference instances directly (STON) or wire maps
	 (legacy MessagePack); both resolve through the same owner logic. Typed
	 envelopes pass through: their payload slots are decoded by the handler
	 that admits the message."

depth >= 64 ifTrue: [ PRCWireValueError signal: 'RPC nesting limit exceeded' ].
(aValue isKindOf: PRCWireObject) ifTrue: [ ^ aValue wireDecodeWith: self depth: depth ].
(aValue isKindOf: Dictionary) ifTrue: [
    (aValue includesKey: '$prc') ifTrue: [
        (aValue at: '$prc') = 'val' ifTrue: [ ^ self decodeCopiedValue: aValue depth: depth + 1 ].
        ^ self decodeReference: aValue ].
    ^ aValue collect: [ :item | self decode: item depth: depth + 1 ] ].
(aValue isKindOf: Array) ifTrue: [
    ^ aValue collect: [ :item | self decode: item depth: depth + 1 ] ].
^ aValue

]

{ #category : 'private' }
PRCReferenceCodec >> decodeCopiedValue: aDictionary depth: depth [
	"Rebuild an allow-listed exact container from a copied-value wire node. The
	allow list keeps the peer from asking this image to instantiate arbitrary
	classes; members decode recursively, so nested references become descriptors
	just as they would anywhere else in a message."
| class items keys values result |
( aDictionary size = 3 or: [ aDictionary size = 4 ] )
	ifFalse: [ PRCWireValueError signal: 'Invalid copied-value node' ].
class := PRCObjectService copyValueClassFor: ( aDictionary at: 'class' ifAbsent: [ nil ] ).
class ifNil: [ PRCWireValueError signal: 'Unsupported copied-value class' ].
class == Dictionary ifTrue: [
	keys := aDictionary at: 'keys' ifAbsent: [ PRCWireValueError signal: 'Invalid copied-value node' ].
	values := aDictionary at: 'values' ifAbsent: [ PRCWireValueError signal: 'Invalid copied-value node' ].
	( keys isArray and: [ values isArray and: [ keys size = values size ] ] )
		ifFalse: [ PRCWireValueError signal: 'Invalid copied-value node' ].
	result := Dictionary new: keys size.
	1 to: keys size do: [ :index |
		result at: ( self decode: ( keys at: index ) depth: depth + 1 )
			put: ( self decode: ( values at: index ) depth: depth + 1 ) ].
	^ result ].
items := aDictionary at: 'items' ifAbsent: [ PRCWireValueError signal: 'Invalid copied-value node' ].
items isArray ifFalse: [ PRCWireValueError signal: 'Invalid copied-value node' ].
items := items collect: [ :each | self decode: each depth: depth + 1 ].
^ class == Array
	ifTrue: [ Array withAll: items ]
	ifFalse: [ class == OrderedCollection
		ifTrue: [ OrderedCollection withAll: items ]
		ifFalse: [ Set withAll: items ] ]
]

{ #category : '\'private\'' }
PRCReferenceCodec >> decodeReference: aDictionary [

	"Owner references resolve to actual local objects before dispatch. Foreign references become tracked descriptors; the connection later creates canonical proxies at object-result boundaries."
| owner identifier metadata reference generation |
(aDictionary size = 6 and: [ (aDictionary at: '$prc') = 'ref'
    and: [ (aDictionary at: 'session' ifAbsent: [ nil ]) = sessionId ] ])
    ifFalse: [ PRCReferenceInvalid signal: 'Invalid or foreign RPC reference' ].
owner := aDictionary at: 'owner'.
identifier := aDictionary at: 'id'.
metadata := aDictionary at: 'meta'.
generation := aDictionary at: 'generation'.
(owner isString and: [ identifier isInteger and: [ identifier > 0
    and: [ (metadata isKindOf: Dictionary) and: [ generation isInteger and: [ generation > 0 ] ] ] ] ])
    ifFalse: [ PRCReferenceInvalid signal: 'Invalid RPC reference fields' ].
owner = localEndpointId ifTrue: [ ^ registry objectAt: identifier ].
owner = remoteEndpointId ifFalse: [ PRCReferenceInvalid signal: 'Unknown RPC reference owner' ].
reference := PRCReference session: sessionId owner: owner id: identifier metadata: metadata.
reference generation: generation.
tracker ifNotNil: [ tracker track: reference ].
^ reference
]

{ #category : 'private' }
PRCReferenceCodec >> decodeReferenceValue: aReference [
	"Owner references resolve to actual local objects before dispatch. Foreign references become tracked descriptors; the connection later creates canonical proxies at object-result boundaries. STON materializes the descriptor without a constructor, so re-check the fields the wire-map path validated."

	| ownerId identifier metadata generation |
	ownerId := aReference ownerId.
	identifier := aReference identifier.
	metadata := aReference metadata.
	generation := aReference generation.
	(ownerId isString and: [
			 identifier isInteger and: [
				 identifier > 0 and: [ (metadata isKindOf: Dictionary) and: [ generation isInteger and: [ generation > 0 ] ] ] ] ]) ifFalse: [
		PRCReferenceInvalid signal: 'Invalid RPC reference fields' ].
	aReference sessionId = sessionId ifFalse: [ PRCReferenceInvalid signal: 'Invalid or foreign RPC reference' ].
	ownerId = localEndpointId ifTrue: [ ^ registry objectAt: identifier ].
	ownerId = remoteEndpointId ifFalse: [ PRCReferenceInvalid signal: 'Unknown RPC reference owner' ].
	tracker ifNotNil: [ tracker track: aReference ].
	^ aReference
]

{ #category : 'encoding' }
PRCReferenceCodec >> encode: aValue depth: depth publications: publications [
	"Keep structural maps and arrays recursive, but treat PRCValueTransfer as
	 one application value. Wire objects encode themselves through the wire
	 protocol; the session policy they call back into lives in this codec."

depth >= 64 ifTrue: [ PRCWireValueError signal: 'RPC nesting limit exceeded' ].
(PRCRemoteObject isProxy: aValue) ifTrue: [
    ^ self encode: aValue prcReference depth: depth publications: publications ].
(PRCObjectService isInstance: aValue of: PRCValueTransfer) ifTrue: [
    ^ self encodeObject: aValue value
        depth: depth publications: publications copyContainers: aValue copyContainers ].
(aValue isKindOf: PRCWireObject) ifTrue: [
    ^ aValue wireEncodeWith: self depth: depth publications: publications ].
(aValue isKindOf: Dictionary) ifTrue: [
    (aValue includesKey: '$prc') ifTrue: [ PRCMessageError signal: 'Reserved RPC map key' ].
    ((PRCRemoteObject localClassOf: aValue) == Dictionary
        and: [ (aValue keys anySatisfy: [ :key | (key isString or: [ key isSymbol ]) not ] )
            and: [ PRCObjectService isCopyValue: aValue ] ] )
        ifTrue: [ ^ self encodeCopiedValue: aValue depth: depth publications: publications ].
    ^ aValue collect: [ :item | self encode: item depth: depth + 1 publications: publications ] ].
(aValue isKindOf: OrderedCollection) ifTrue: [
    ((PRCRemoteObject localClassOf: aValue) == OrderedCollection
        and: [ PRCObjectService isCopyValue: aValue ])
        ifTrue: [ ^ self encodeCopiedValue: aValue depth: depth publications: publications ].
    ^ aValue collect: [ :item | self encode: item depth: depth + 1 publications: publications ] ].
(aValue isKindOf: Array) ifTrue: [
    ^ aValue collect: [ :item | self encode: item depth: depth + 1 publications: publications ] ].
(aValue isKindOf: Set) ifTrue: [
    ((PRCRemoteObject localClassOf: aValue) == Set
        and: [ PRCObjectService isCopyValue: aValue ])
        ifTrue: [ ^ self encodeCopiedValue: aValue depth: depth publications: publications ] ].
^ aValue

]

{ #category : '\'private\'' }
PRCReferenceCodec >> encode: aValue publications: publications [

^ self encode: aValue depth: 0 publications: publications
]

{ #category : '\'private\'' }
PRCReferenceCodec >> encodeCopiedValue: aCollection depth: depth publications: publications [

	"Copy-by-value wire node: a tagged map that rebuilds an exact local
	container on the peer. Members go through the full encode so proxies and
	descriptors nested inside a copied graph still travel as references."

	| class items |
	class := PRCRemoteObject localClassOf: aCollection.
	class == Dictionary ifTrue: [
		^ Dictionary newFrom: {
			'$prc' -> 'val'.
			'class' -> class name asString.
			'keys' -> (aCollection keys
				collect: [ :each | self encode: each depth: depth + 1 publications: publications ]).
			'values' -> (aCollection values
				collect: [ :each | self encode: each depth: depth + 1 publications: publications ]) } ].
	items := OrderedCollection new: aCollection size.
	aCollection do: [ :each |
		items add: (self encode: each depth: depth + 1 publications: publications) ].
	^ Dictionary newFrom: {
		'$prc' -> 'val'.
		'class' -> class name asString.
		'items' -> items asArray }
]

{ #category : 'private' }
PRCReferenceCodec >> encodeObject: anObject depth: depth publications: publications [
^ self encodeObject: anObject depth: depth publications: publications copyContainers: false
]

{ #category : 'Protocol (private) - 4 selector(s)' }
PRCReferenceCodec >> encodeObject: anObject depth: depth publications: publications copyContainers: copyContainers [
	"The exact copy policy matters: CompiledMethod inherits ByteArray but is not
	an exact ByteArray. Small scalars pass through raw. A literal-closed container
	copies only when this is an argument transfer and the peer does not already
	hold it, so results stay one reference and aliasing survives; everything else
	reuses an identity ID and publishes it only when the frame is encoded."
| identifier reference |
(( PRCRemoteObject isProxy: anObject ) or: [ PRCObjectService isInstance: anObject of: PRCReference ])
    ifTrue: [ ^ self encode: anObject depth: depth publications: publications ].
( PRCObjectService isCopyValue: anObject ) ifTrue: [
    ( PRCObjectService isCopyValueContainer: anObject )
        ifFalse: [ ^ anObject ].
    ( copyContainers and: [ ( registry exportedIdFor: anObject ) isNil ] )
        ifTrue: [ ^ self encodeCopiedValue: anObject depth: depth publications: publications ] ].
identifier := registry automaticIdFor: anObject.
reference := PRCReference session: sessionId owner: localEndpointId id: identifier
    metadata: ( PRCReference metadataFor: anObject ).
^ self encode: reference depth: depth publications: publications
]

{ #category : 'private' }
PRCReferenceCodec >> encodeReference: aReference publications: publications [
	"Session policy for an outgoing descriptor: validate it, then pin a fresh
	 generation when we own it, or pass through the owner generation. The
	 descriptor the application still holds is never mutated."

	| generation |
	self validate: aReference.
	generation := aReference ownerId = localEndpointId
		ifTrue: [ registry publishId: aReference identifier into: publications ]
		ifFalse: [ aReference generation ].
	^ aReference copyWithGeneration: generation

]

{ #category : '\'initialization\'' }
PRCReferenceCodec >> initializeSession: aSessionId local: aLocalId remote: aRemoteId registry: aRegistry [

	sessionId := aSessionId.
	localEndpointId := aLocalId.
	remoteEndpointId := aRemoteId.
	registry := aRegistry.
	^ self
]

{ #category : 'private' }
PRCReferenceCodec >> observeAbandonedReference: aReference [
	"Foreign descriptors found in rejected content must still be tracked, or a
	 later drop could leave the owner pinned forever."

	aReference ownerId = remoteEndpointId ifTrue: [
		[ self decodeReferenceValue: aReference ] on: Error do: [ :ignored | ] ]

]

{ #category : '\'private\'' }
PRCReferenceCodec >> observeAbandonedReferencesIn: aValue [
(aValue isKindOf: PRCWireObject) ifTrue: [
    aValue observeAbandonedWith: self.
    ^ self ].
(aValue isKindOf: Dictionary) ifTrue: [
    (aValue includesKey: '$prc') ifTrue: [
        (aValue at: 'owner' ifAbsent: [ nil ]) = remoteEndpointId ifTrue: [
            [ self decodeReference: aValue ] on: Error do: [ :ignored | ] ].
        ^ self ].
    aValue valuesDo: [ :each | self observeAbandonedReferencesIn: each ].
    ^ self ].
aValue isArray ifTrue: [ aValue do: [ :each | self observeAbandonedReferencesIn: each ] ]

]

{ #category : '\'initialization\'' }
PRCReferenceCodec >> tracker: aTracker [

	tracker := aTracker
]

{ #category : '\'private\'' }
PRCReferenceCodec >> validate: aReference [

aReference sessionId = sessionId ifFalse: [ PRCReferenceInvalid signal: 'Reference belongs to another RPC session' ].
aReference ownerId = localEndpointId ifTrue: [ registry objectAt: aReference identifier. ^ self ].
aReference ownerId = remoteEndpointId ifFalse: [ PRCReferenceInvalid signal: 'Unknown RPC reference owner' ].
(tracker notNil and: [ tracker isRevokedId: aReference identifier ])
    ifTrue: [ PRCReferenceExpired signal: 'Released or expired RPC reference' ]
]
