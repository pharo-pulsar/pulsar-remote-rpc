"
I am the abstraction over the wire message encoding. PRCFrame holds one codec instance per connection; PRCConnection may swap it after hello negotiation. Implementations map the value trees produced by PRCReferenceCodec to bytes and back, and own their concrete wire format.
"
Class {
	#name : 'PRCWireCodec',
	#superclass : 'Object',
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'as yet unclassified' }
PRCWireCodec class >> hexDump: aByteArray [
	| stream |
	stream := WriteStream on: String new.
	( aByteArray first: ( 32 min: aByteArray size ) ) do: [ :each |
		stream nextPutAll: ( each printStringHex paddedTo: 2 with: $0 ); nextPut: $  ].
	^ stream contents
]

{ #category : 'as yet unclassified' }
PRCWireCodec class >> logFrame: aString [
	PRCConnection logEvent: aString
]

{ #category : 'accessing' }
PRCWireCodec class >> wireCodecClasses [
	"Wire names are stable tokens; every name ever announced must stay
	resolvable."

	^ {
		('msgpack' -> PRCMessagePackCodec).
		('ston' -> PRCStonCodec).
		('soil' -> PRCSoilCodec) } asDictionary
]

{ #category : 'accessing' }
PRCWireCodec class >> wireCodecNamed: aString [
	"Answer the codec class announced on the wire under aString, or nil when unknown."

	^ aString isString
		  ifTrue: [ self wireCodecClasses at: aString ifAbsent: [ nil ] ]
		  ifFalse: [ nil ]
]

{ #category : 'decoding' }
PRCWireCodec >> decode: aByteArray [
	"Answer the wire value tree held in aByteArray. Subclasses own the concrete format."

	self subclassResponsibility
]

{ #category : 'encoding' }
PRCWireCodec >> encode: anObject [
	"Answer the bytes for one wire value tree. Subclasses own the concrete format."

	self subclassResponsibility
]

{ #category : 'testing' }
PRCWireCodec >> validateWireValue: value depth: depth [
	"Validate one decoded or outbound tree against the bounded wire value model:
	a depth limit plus a whitelist of plain values and our own typed wire objects.
	Every codec that accepts untrusted material must pass through here."

	depth >= 64 ifTrue: [ self error: 'Wire nesting limit exceeded' ].
	(value isNil or: [ value == true or: [ value == false ] ]) ifTrue: [ ^ self ].
	(value isInteger or: [ value isSymbol or: [ value isCharacter or: [ value isFloat ] ] ]) ifTrue: [ ^ self ].
	(value isKindOf: String) ifTrue: [ ^ self ].
	(value isKindOf: ByteArray) ifTrue: [ ^ self ].
	(value isKindOf: Dictionary) ifTrue: [
			value keysAndValuesDo: [ :key :item |
					(key isString or: [ key isSymbol ]) ifFalse: [ self error: 'RPC map keys must be strings' ].
					self validateWireValue: item depth: depth + 1 ].
			^ self ].
	((value isKindOf: Array) or: [ value isKindOf: OrderedCollection ]) ifTrue: [
			value do: [ :item | self validateWireValue: item depth: depth + 1 ].
			^ self ].
	(value isKindOf: PRCWireObject) ifTrue: [
			value wireValidatableValues do: [ :item | self validateWireValue: item depth: depth + 1 ].
			^ self ].
	self error: 'Unsupported wire value: ' , value class name
]
