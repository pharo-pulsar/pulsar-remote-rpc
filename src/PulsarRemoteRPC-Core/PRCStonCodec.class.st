"
I am the STON wire codec. I encode the bounded value trees PRCReferenceCodec produces as UTF-8 STON text and decode them back, validating both directions against the same value model PRCMessagePackCodec writes. STON is text-portable across Smalltalk families and human-readable on the wire, at the cost of larger frames than MessagePack.
"
Class {
	#name : 'PRCStonCodec',
	#superclass : 'PRCWireCodec',
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'decoding' }
PRCStonCodec >> decode: aByteArray [
	"Decode UTF-8 STON text into a wire value tree, rejecting anything outside
	 the bounded value model. STON already resolved any classes named in the
	 text; the validation keeps such graphs from reaching dispatch. The reader
	 must consume the whole frame: STON fromString: silently ignores trailing
	 bytes, which would turn a corrupt frame into a silent partial value."

	| reader value |
	reader := STONReader on: aByteArray utf8Decoded readStream.
	value := reader next.
	reader atEnd ifFalse: [ self error: 'Trailing data after STON wire value' ].
	self validateWireValue: value depth: 0.
	^ value
]

{ #category : 'encoding' }
PRCStonCodec >> encode: anObject [
	"Encode one wire value tree as UTF-8 STON text. The tree is validated with
	 the same bounded value model PRCMessagePackCodec writes, so a hostile or
	 accidental object graph fails here rather than reaching the socket."

	self validateWireValue: anObject depth: 0.
	^ (STON toString: anObject) utf8Encoded
]

{ #category : 'private' }
PRCStonCodec >> validateWireValue: value depth: depth [
	depth >= 64 ifTrue: [ self error: 'STON nesting limit exceeded' ].
	( value isNil or: [ value == true or: [ value == false ] ] ) ifTrue: [ ^ self ].
	( value isInteger or: [ value isSymbol or: [ value isCharacter or: [ value isFloat ] ] ] )
		ifTrue: [ ^ self ].
	( value isKindOf: String ) ifTrue: [ ^ self ].
	( value isKindOf: ByteArray ) ifTrue: [ ^ self ].
	( value isKindOf: Dictionary ) ifTrue: [
		value keysAndValuesDo: [ :key :item |
			( key isString or: [ key isSymbol ] ) ifFalse: [ self error: 'RPC map keys must be strings' ].
			self validateWireValue: item depth: depth + 1 ].
		^ self ].
	( ( value isKindOf: Array ) or: [ value isKindOf: OrderedCollection ] ) ifTrue: [
		value do: [ :item | self validateWireValue: item depth: depth + 1 ].
		^ self ].
	( value isKindOf: PRCWireObject ) ifTrue: [
		value wireValidatableValues do: [ :item | self validateWireValue: item depth: depth + 1 ].
		^ self ].
	self error: 'Unsupported STON wire value: ' , value class name

]
