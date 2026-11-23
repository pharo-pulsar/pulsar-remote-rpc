"
Round-trip and rejection tests for PRCSoilCodec, mirroring the STON codec suite:
the same bounded value model must hold regardless of framing.
"
Class {
	#name : 'PRCSoilCodecTest',
	#superclass : 'TestCase',
	#category : 'PulsarRemoteRPC-Tests',
	#package : 'PulsarRemoteRPC-Tests'
}

{ #category : 'tests' }
PRCSoilCodecTest >> testAnnouncedUnderStableWireName [
	self assert: ( PRCWireCodec wireCodecNamed: 'soil' ) equals: PRCSoilCodec.
	self assert: PRCConnection wireCodecPreferences first equals: 'soil'.
	self assert: PRCConnection wireCodecPreferences last equals: 'msgpack'
]

{ #category : 'tests' }
PRCSoilCodecTest >> testRejectsMalformedAndUnsupportedValues [
	| codec |
	codec := PRCSoilCodec new.
	self should: [ codec decode: (Object new soilSerialize) ] raise: PRCWireValueError.
	self should: [ codec decode: #( 255 254 253 ) ] raise: Error.
	self should: [ codec decode: ByteArray new ] raise: Error.
	self should: [ codec encode: Object new ] raise: PRCWireValueError.
	self should: [ codec encode: (Dictionary newFrom: { (Object new -> 1) }) ] raise: PRCWireValueError.
	self should: [ codec encode: (Set with: 1) ] raise: PRCWireValueError
]

{ #category : 'tests' }
PRCSoilCodecTest >> testRejectsNestingBeyondTheDepthLimit [
	| codec inner |
	codec := PRCSoilCodec new.
	inner := #( 1 ).
	70 timesRepeat: [ inner := Array with: inner ].
	self should: [ codec encode: inner ] raise: Error
]

{ #category : 'tests' }
PRCSoilCodecTest >> testRoundTripsValues [
	| codec original result |
	codec := PRCSoilCodec new.
	original := Dictionary newFrom: {
		('name' -> 'élève').
		('nil' -> nil).
		('bool' -> false).
		('symbol' -> #pinned).
		('char' -> $x).
		('items' -> #( 0 127 128 65535 65536 -1 -33 -129 -32769 9223372036854775807 -9223372036854775808 )).
		('blob' -> #[ 0 1 255 ]).
		('float' -> 3.25).
		('nested' -> (OrderedCollection with: 'a' with: (Array with: 1 with: nil))) }.
	result := codec decode: (codec encode: original).
	self assert: result equals: original
]

{ #category : 'tests' }
PRCSoilCodecTest >> testTypedEnvelopesCrossAsInstances [
	| codec request decoded |
	codec := PRCSoilCodec new.
	request := PRCRequestMessage
		id: 9
		method: 'echo'
		parameters: 'payload'
		depth: 1
		lane: 'bulk'
		hold: 250
		debug: true.
	decoded := codec decode: (codec encode: request).
	self assert: decoded class equals: PRCRequestMessage.
	self assert: decoded identifier equals: 9.
	self assert: decoded lane equals: 'bulk'.
	self assert: decoded hold equals: 250.
	self assert: decoded debug equals: true.
	"Payloads are validated recursively: a message smuggling a live object fails."
	request parameters: Object new.
	self should: [ codec encode: request ] raise: Error
]
