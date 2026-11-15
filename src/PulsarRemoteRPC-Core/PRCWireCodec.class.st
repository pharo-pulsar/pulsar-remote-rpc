"
I am the abstraction over the wire message encoding. PRCFrame holds one codec instance per connection; PRCConnection may swap it after hello negotiation. Implementations map the value trees produced by PRCReferenceCodec to bytes and back, and own their concrete wire format.
"
Class {
	#name : 'PRCWireCodec',
	#superclass : 'Object',
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'private' }
PRCWireCodec class >> wireCodecClasses [
	"Wire names are stable tokens; every name ever announced must stay resolvable."

	^ {
		  ('msgpack' -> PRCMessagePackCodec).
		  ('ston' -> PRCStonCodec) } asDictionary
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
