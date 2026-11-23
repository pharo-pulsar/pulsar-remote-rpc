"
I test the STON wire codec: value round-trips and rejection of anything outside the bounded wire value model.
"
Class {
	#name : 'PRCStonCodecTest',
	#superclass : 'TestCase',
	#category : 'PulsarRemoteRPC-Tests',
	#package : 'PulsarRemoteRPC-Tests'
}

{ #category : 'tests' }
PRCStonCodecTest >> testRejectsMalformedAndUnsupportedValues [

	| codec |
	codec := PRCStonCodec new.
	self should: [ codec decode: (STON toString: Object new) utf8Encoded ] raise: PRCWireValueError.
	self should: [ codec decode: #[ 255 254 253 ] ] raise: Error.
	self should: [ codec decode: '[]]' utf8Encoded ] raise: PRCWireValueError.
	self should: [ codec encode: Object new ] raise: PRCWireValueError.
	self should: [ codec encode: (Dictionary newFrom: { (Object new -> 1) }) ] raise: PRCWireValueError.
	self should: [ codec encode: (Set with: 1) ] raise: PRCWireValueError
]

{ #category : 'tests' }
PRCStonCodecTest >> testRejectsNestingBeyondTheDepthLimit [

	| codec inner deepText |
	codec := PRCStonCodec new.
	inner := #( 1 ).
	70 timesRepeat: [ inner := Array with: inner ].
	self should: [ codec encode: inner ] raise: Error.
	deepText := String new: 71 withAll: $[.
	self should: [ codec decode: (deepText , ']') utf8Encoded ] raise: Error
]

{ #category : 'tests' }
PRCStonCodecTest >> testRoundTripsValues [

	| codec original result |
	codec := PRCStonCodec new.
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
PRCStonCodecTest >> testTypedEnvelopesCrossAsInstances [

	| codec request decoded |
	codec := PRCStonCodec new.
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
