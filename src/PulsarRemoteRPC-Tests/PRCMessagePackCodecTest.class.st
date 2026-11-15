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
self should: [ codec decode: #[199 4 1 97] ] raise: Error.
self should: [ codec decode: #[199 1 127 0] ] raise: Error.
self should: [ codec decode: #[214 2 0 17 0 0] ] raise: Error.
self should: [ codec decode: #[214 2 0 0 216 0] ] raise: Error
]

{ #category : 'tests' }
PRCMessagePackCodecTest >> testRejectsMalformedAndUnsupportedValues [
	| codec |
	codec := PRCMessagePackCodec new.
	self should: [ codec decode: #[218 0 4 65] ] raise: Error.
	self should: [ codec decode: #[192 0] ] raise: Error.
	self should: [ codec encode: Object new ] raise: Error.
	self should: [ codec encode: 18446744073709551616 ] raise: Error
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
