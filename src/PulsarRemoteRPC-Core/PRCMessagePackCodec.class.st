"
Encode the bounded wire-value subset of MessagePack, including explicit Symbol and Character extension types. This class knows scalars, arrays, maps and bytes, but no application object identity: PRCReferenceCodec converts references to tagged wire maps before this codec writes them. Unsupported or overlarge values fail encoding rather than silently serializing an object graph.
"
Class {
	#name : 'PRCMessagePackCodec',
	#superclass : 'PRCWireCodec',
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'decoding' }
PRCMessagePackCodec >> decode: bytes [
	| stream value |
	[
	stream := bytes readStream.
	value := self readFrom: stream depth: 0.
	stream atEnd ifFalse: [ self error: 'Trailing MessagePack bytes' ].
	(value isKindOf: Dictionary) ifTrue: [ (value includesKey: 't') ifTrue: [ ^ PRCWireMessage messageFromWireMap: value ] ].
	^ value ]
		on: Error
		do: [ :error |
			self class logFrame: ( 'msgpack DECODE FAILED n=' , bytes size printString , ' head=' , ( self class hexDump: bytes ) , ' ' , error class name asString , ': ' , ( [ error messageText asString ] on: Error do: [ :ignored | '?' ] ) ).
			error pass ]
]

{ #category : 'encoding' }
PRCMessagePackCodec >> encode: anObject [
	| stream |
	stream := ByteArray new writeStream.
	self write: anObject on: stream depth: 0.
	^ stream contents
]

{ #category : 'decoding' }
PRCMessagePackCodec >> readArray: count from: stream depth: depth [
	| result |
	count > (stream size - stream position) ifTrue: [ self error: 'Invalid MessagePack array length' ].
	result := Array new: count.
	1 to: count do: [ :index | result at: index put: (self readFrom: stream depth: depth + 1) ].
	^ result
]

{ #category : 'decoding' }
PRCMessagePackCodec >> readByte: stream [
	stream atEnd ifTrue: [ self error: 'Truncated MessagePack value' ].
	^ stream next
]

{ #category : 'decoding' }
PRCMessagePackCodec >> readBytes: count from: stream [
	count > (stream size - stream position) ifTrue: [ self error: 'Truncated MessagePack value' ].
	^ stream next: count
]

{ #category : 'private' }
PRCMessagePackCodec >> readExtension: size from: stream [
| type codePoint |
type := self readByte: stream.
type = 1 ifTrue: [ ^ (self readBytes: size from: stream) utf8Decoded asSymbol ].
(type = 2 and: [ size = 4 ]) ifTrue: [
    codePoint := self readUnsigned: 4 from: stream.
    (codePoint <= 16r10FFFF and: [ (codePoint between: 16rD800 and: 16rDFFF) not ])
        ifFalse: [ self error: 'Invalid Character code point' ].
    ^ Character value: codePoint ].
self error: 'Unsupported RPC extension'
]

{ #category : 'decoding' }
PRCMessagePackCodec >> readFrom: stream depth: depth [
	| code size result |
	depth >= 64 ifTrue: [ self error: 'MessagePack nesting limit exceeded' ].
	code := self readByte: stream.
	code <= 127 ifTrue: [ ^ code ].
	code >= 224 ifTrue: [ ^ code - 256 ].
	(code between: 16rA0 and: 16rBF) ifTrue: [ ^ (self readBytes: code - 16rA0 from: stream) utf8Decoded ].
	(code between: 16r90 and: 16r9F) ifTrue: [ ^ self readArray: code - 16r90 from: stream depth: depth ].
	(code between: 16r80 and: 16r8F) ifTrue: [ ^ self readMap: code - 16r80 from: stream depth: depth ].
	code = 16rC0 ifTrue: [ ^ nil ].
	code = 16rC2 ifTrue: [ ^ false ].
	code = 16rC3 ifTrue: [ ^ true ].
	code = 16rC4 ifTrue: [ ^ self readBytes: (self readUnsigned: 1 from: stream) from: stream ].
	code = 16rC5 ifTrue: [ ^ self readBytes: (self readUnsigned: 2 from: stream) from: stream ].
	code = 16rC6 ifTrue: [ ^ self readBytes: (self readUnsigned: 4 from: stream) from: stream ].
	code = 16rC7 ifTrue: [ ^ self readExtension: (self readUnsigned: 1 from: stream) from: stream ].
	code = 16rC8 ifTrue: [ ^ self readExtension: (self readUnsigned: 2 from: stream) from: stream ].
	code = 16rC9 ifTrue: [ ^ self readExtension: (self readUnsigned: 4 from: stream) from: stream ].
	code = 16rD6 ifTrue: [ ^ self readExtension: 4 from: stream ].
	code = 16rCB ifTrue: [ ^ Float fromIEEE64BitWord: (self readUnsigned: 8 from: stream) ].
	code = 16rCC ifTrue: [ ^ self readUnsigned: 1 from: stream ].
	code = 16rCD ifTrue: [ ^ self readUnsigned: 2 from: stream ].
	code = 16rCE ifTrue: [ ^ self readUnsigned: 4 from: stream ].
	code = 16rCF ifTrue: [ ^ self readUnsigned: 8 from: stream ].
	(code between: 16rD0 and: 16rD3) ifTrue: [
		size := #(1 2 4 8) at: code - 16rD0 + 1.
		result := self readUnsigned: size from: stream.
		^ result >= (1 bitShift: size * 8 - 1) ifTrue: [ result - (1 bitShift: size * 8) ] ifFalse: [ result ] ].
	code = 16rD9 ifTrue: [ ^ (self readBytes: (self readUnsigned: 1 from: stream) from: stream) utf8Decoded ].
	code = 16rDA ifTrue: [ ^ (self readBytes: (self readUnsigned: 2 from: stream) from: stream) utf8Decoded ].
	code = 16rDB ifTrue: [ ^ (self readBytes: (self readUnsigned: 4 from: stream) from: stream) utf8Decoded ].
	code = 16rDC ifTrue: [ ^ self readArray: (self readUnsigned: 2 from: stream) from: stream depth: depth ].
	code = 16rDD ifTrue: [ ^ self readArray: (self readUnsigned: 4 from: stream) from: stream depth: depth ].
	code = 16rDE ifTrue: [ ^ self readMap: (self readUnsigned: 2 from: stream) from: stream depth: depth ].
	code = 16rDF ifTrue: [ ^ self readMap: (self readUnsigned: 4 from: stream) from: stream depth: depth ].
	self error: 'Unsupported MessagePack type'
]

{ #category : 'decoding' }
PRCMessagePackCodec >> readMap: count from: stream depth: depth [
	| result key |
	count > ((stream size - stream position) // 2) ifTrue: [ self error: 'Invalid MessagePack map length' ].
	result := Dictionary new: count.
	count timesRepeat: [
		key := self readFrom: stream depth: depth + 1.
		key isString ifFalse: [ self error: 'RPC map keys must be strings' ].
		result at: key put: (self readFrom: stream depth: depth + 1) ].
	^ result
]

{ #category : 'decoding' }
PRCMessagePackCodec >> readUnsigned: count from: stream [
	| result |
	result := 0.
	count timesRepeat: [ result := (result bitShift: 8) + (self readByte: stream) ].
	^ result
]

{ #category : 'encoding' }
PRCMessagePackCodec >> write: value on: stream depth: depth [

	depth >= 64 ifTrue: [ self error: 'MessagePack nesting limit exceeded' ].
	value ifNil: [
			stream nextPut: 16rC0.
			^ self ].
	value == true ifTrue: [
			stream nextPut: 16rC3.
			^ self ].
	value == false ifTrue: [
			stream nextPut: 16rC2.
			^ self ].
	value isInteger ifTrue: [ ^ self writeInteger: value on: stream ].
	value isSymbol ifTrue: [ ^ self writeExtension: 1 bytes: value asString utf8Encoded on: stream ].
	value isCharacter ifTrue: [
			stream
				nextPut: 16rD6;
				nextPut: 2.
			^ self writeUnsigned: value codePoint bytes: 4 on: stream ].
	( value isKindOf: String ) ifTrue: [ ^ self writeString: value on: stream ].
	( value isKindOf: ByteArray ) ifTrue: [ ^ self writeBinary: value on: stream ].
	( value isKindOf: Float ) ifTrue: [
			stream nextPut: 16rCB.
			^ self writeUnsigned: value asIEEE64BitWord bytes: 8 on: stream ].
	( value isKindOf: Dictionary ) ifTrue: [
			self
				writeLength: value size
				fixLimit: 15
				fixBase: 16r80
				code16: 16rDE
				code32: 16rDF
				on: stream.
			value keysAndValuesDo: [ :key :item |
					( key isString or: [ key isSymbol ] ) ifFalse: [ self error: 'RPC map keys must be strings' ].
					self write: key asString on: stream depth: depth + 1.
					self write: item on: stream depth: depth + 1 ].
			^ self ].
	( ( value isKindOf: Array ) or: [ value isKindOf: OrderedCollection ] ) ifTrue: [
			self
				writeLength: value size
				fixLimit: 15
				fixBase: 16r90
				code16: 16rDC
				code32: 16rDD
				on: stream.
			value do: [ :item | self write: item on: stream depth: depth + 1 ].
			^ self ].
	( value isKindOf: PRCWireObject ) ifTrue: [
			^ self write: value asWireMap on: stream depth: depth ].
	self error: 'Unsupported RPC value: ' , value class name

]

{ #category : 'encoding' }
PRCMessagePackCodec >> writeBinary: bytes on: stream [
	bytes size <= 16rFF ifTrue: [ stream nextPut: 16rC4. self writeUnsigned: bytes size bytes: 1 on: stream ] ifFalse: [
		bytes size <= 16rFFFF ifTrue: [ stream nextPut: 16rC5. self writeUnsigned: bytes size bytes: 2 on: stream ] ifFalse: [
			stream nextPut: 16rC6. self writeUnsigned: bytes size bytes: 4 on: stream ] ].
	stream nextPutAll: bytes
]

{ #category : 'private' }
PRCMessagePackCodec >> writeExtension: type bytes: bytes on: stream [
bytes size <= 16rFF ifTrue: [
    stream nextPut: 16rC7. self writeUnsigned: bytes size bytes: 1 on: stream ] ifFalse: [
    bytes size <= 16rFFFF ifTrue: [
        stream nextPut: 16rC8. self writeUnsigned: bytes size bytes: 2 on: stream ] ifFalse: [
        stream nextPut: 16rC9. self writeUnsigned: bytes size bytes: 4 on: stream ] ].
stream nextPut: type; nextPutAll: bytes
]

{ #category : 'encoding' }
PRCMessagePackCodec >> writeInteger: value on: stream [
	(value between: 0 and: 127) ifTrue: [ stream nextPut: value. ^ self ].
	(value between: -32 and: -1) ifTrue: [ stream nextPut: value + 256. ^ self ].
	value >= 0 ifTrue: [
		value <= 16rFF ifTrue: [ stream nextPut: 16rCC. ^ self writeUnsigned: value bytes: 1 on: stream ].
		value <= 16rFFFF ifTrue: [ stream nextPut: 16rCD. ^ self writeUnsigned: value bytes: 2 on: stream ].
		value <= 16rFFFFFFFF ifTrue: [ stream nextPut: 16rCE. ^ self writeUnsigned: value bytes: 4 on: stream ].
		value <= 16rFFFFFFFFFFFFFFFF ifTrue: [ stream nextPut: 16rCF. ^ self writeUnsigned: value bytes: 8 on: stream ] ]
	ifFalse: [
		value >= -128 ifTrue: [ stream nextPut: 16rD0. ^ self writeUnsigned: (value bitAnd: 16rFF) bytes: 1 on: stream ].
		value >= -32768 ifTrue: [ stream nextPut: 16rD1. ^ self writeUnsigned: (value bitAnd: 16rFFFF) bytes: 2 on: stream ].
		value >= -2147483648 ifTrue: [ stream nextPut: 16rD2. ^ self writeUnsigned: (value bitAnd: 16rFFFFFFFF) bytes: 4 on: stream ].
		value >= -9223372036854775808 ifTrue: [ stream nextPut: 16rD3. ^ self writeUnsigned: (value bitAnd: 16rFFFFFFFFFFFFFFFF) bytes: 8 on: stream ] ].
	self error: 'Integer outside MessagePack 64-bit range'
]

{ #category : 'encoding' }
PRCMessagePackCodec >> writeLength: length fixLimit: limit fixBase: base code16: code16 code32: code32 on: stream [
	length <= limit ifTrue: [ stream nextPut: base + length. ^ self ].
	length <= 16rFFFF ifTrue: [ stream nextPut: code16. ^ self writeUnsigned: length bytes: 2 on: stream ].
	length <= 16rFFFFFFFF ifTrue: [ stream nextPut: code32. ^ self writeUnsigned: length bytes: 4 on: stream ].
	self error: 'MessagePack length exceeds 32-bit range'
]

{ #category : 'encoding' }
PRCMessagePackCodec >> writeString: value on: stream [
	| bytes |
	bytes := value utf8Encoded.
	bytes size <= 31 ifTrue: [ stream nextPut: 16rA0 + bytes size ] ifFalse: [
		bytes size <= 16rFF ifTrue: [ stream nextPut: 16rD9. self writeUnsigned: bytes size bytes: 1 on: stream ] ifFalse: [
			bytes size <= 16rFFFF ifTrue: [ stream nextPut: 16rDA. self writeUnsigned: bytes size bytes: 2 on: stream ] ifFalse: [
				stream nextPut: 16rDB. self writeUnsigned: bytes size bytes: 4 on: stream ] ] ].
	stream nextPutAll: bytes
]

{ #category : 'encoding' }
PRCMessagePackCodec >> writeUnsigned: value bytes: count on: stream [
	count - 1 to: 0 by: -1 do: [ :shift | stream nextPut: ((value bitShift: shift * -8) bitAnd: 16rFF) ]
]
