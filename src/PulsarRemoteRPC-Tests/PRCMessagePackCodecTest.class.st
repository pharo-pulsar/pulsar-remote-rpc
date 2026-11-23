"
Wire-value codec round trips, rejection of unsupported values, and extension type fidelity for Symbols and Characters. These tests exercise bytes, not remote object identity.
"
Class {
	#name : 'PRCMessagePackCodecTest',
	#superclass : 'TestCase',
	#category : 'PulsarRemoteRPC-Tests',
	#package : 'PulsarRemoteRPC-Tests'
}

{ #category : 'tests' }
PRCMessagePackCodecTest >> testKnownMessagePackBytes [
	| codec |
	codec := PRCMessagePackCodec new.
	self assert: (codec encode: #(1 -1 true nil)) equals: #[148 1 255 195 192].
	self assert: (codec decode: #[130 161 97 1 161 98 162 104 105]) equals: (Dictionary newFrom: { 'a' -> 1. 'b' -> 'hi' })
]

{ #category : 'tests' }
PRCMessagePackCodecTest >> testMalformedTypedValuesAreRejected [
| codec |
codec := PRCMessagePackCodec new.
self should: [ codec decode: #[199 4 1 97] ] raise: PRCWireValueError.
self should: [ codec decode: #[199 1 127 0] ] raise: PRCWireValueError.
self should: [ codec decode: #[214 2 0 17 0 0] ] raise: PRCWireValueError.
self should: [ codec decode: #[214 2 0 0 216 0] ] raise: PRCWireValueError
]

{ #category : 'tests' }
PRCMessagePackCodecTest >> testRejectsMalformedAndUnsupportedValues [
	| codec |
	codec := PRCMessagePackCodec new.
	self should: [ codec decode: #[218 0 4 65] ] raise: PRCWireValueError.
	self should: [ codec decode: #[192 0] ] raise: PRCWireValueError.
	self should: [ codec encode: Object new ] raise: PRCWireValueError.
	self should: [ codec encode: 18446744073709551616 ] raise: PRCWireValueError
]

{ #category : 'tests' }
PRCMessagePackCodecTest >> testRoundTripsValues [
	| codec original result |
	codec := PRCMessagePackCodec new.
	original := Dictionary newFrom: {
		'name' -> 'élève'. 'nil' -> nil. 'bool' -> true.
		'items' -> #(0 127 128 65535 65536 -1 -33 -129 -32769 9223372036854775807 -9223372036854775808).
		'blob' -> #[0 1 255]. 'float' -> 3.25 }.
	result := codec decode: (codec encode: original).
	self assert: result equals: original
]

{ #category : 'tests' }
PRCMessagePackCodecTest >> testSymbolsAndCharactersRetainTypes [
| codec symbol character |
codec := PRCMessagePackCodec new.
symbol := #élève:.
character := Character value: 16r1F680.
self assert: (codec decode: (codec encode: symbol)) identicalTo: symbol.
self assert: (codec decode: (codec encode: character)) identicalTo: character.
self assert: (codec encode: #a) equals: #[199 1 1 97].
self assert: (codec encode: $A) equals: #[214 2 0 0 0 65].
self deny: (codec decode: (codec encode: 'a')) isSymbol
]

{ #category : 'tests' }
PRCMessagePackCodecTest >> testTypedEnvelopesRoundTripThroughLegacyWireMaps [

	| codec request result failure decoded |
	codec := PRCMessagePackCodec new.
	request := PRCRequestMessage
		           id: 7
		           method: 'math'
		           parameters: #( 1 2 )
		           depth: 0
		           lane: 'interactive'
		           hold: nil
		           debug: false.
	decoded := codec decode: (codec encode: request).
	self assert: decoded class equals: PRCRequestMessage.
	self assert: decoded identifier equals: 7.
	self assert: decoded method equals: 'math'.
	self assert: decoded parameters equals: #( 1 2 ).
	result := PRCResultMessage id: 7 value: 'ok'.
	self assert: (codec decode: (codec encode: result)) class name equals: 'PRCResultMessage'.
	failure := PRCFailureMessage
		           id: 7
		           code: 'HandlerError'
		           message: 'boom'
		           failureId: 'F1'
		           failureOwner: 'peer'.
	decoded := codec decode: (codec encode: failure).
	self assert: decoded class equals: PRCFailureMessage.
	self assert: decoded failureId equals: 'F1'.
	self assert: (codec decode: (codec encode: (PRCCancelMessage id: 7))) class name equals: 'PRCCancelMessage'
]
