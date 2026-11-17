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
	[
	reader := STONReader on: aByteArray utf8Decoded readStream.
	value := reader next.
	reader atEnd ifFalse: [ self error: 'Trailing data after STON wire value' ].
	self validateWireValue: value depth: 0.
	^ value ]
		on: Error
		do: [ :error |
			self class logFrame: ( 'ston DECODE FAILED n=' , aByteArray size printString , ' head=' , ( self class hexDump: aByteArray ) , ' ' , error class name asString , ': ' , ( [ error messageText asString ] on: Error do: [ :ignored | '?' ] ) ).
			error pass ]
]

{ #category : 'encoding' }
PRCStonCodec >> encode: anObject [
	"Encode one wire value tree as UTF-8 STON text. The tree is validated with
	 the same bounded value model PRCMessagePackCodec writes, so a hostile or
	 accidental object graph fails here rather than reaching the socket."

	| bytes |
	[
		self validateWireValue: anObject depth: 0.
		bytes := (STON toString: anObject) utf8Encoded ]
		on: Error
		do: [ :error |
			self class logFrame: ( 'ston ENCODE FAILED ' , anObject class name asString , ' ' , error class name asString , ': ' , ( [ error messageText asString ] on: Error do: [ :ignored | '?' ] ) ).
			error pass ].
	^ bytes
]
