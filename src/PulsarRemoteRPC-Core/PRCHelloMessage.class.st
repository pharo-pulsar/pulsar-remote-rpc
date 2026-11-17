"
I am the RPC handshake announcement. Hello crosses the socket before codec negotiation, so my wire form stays the pinned legacy MessagePack map shape; typed consumers reach me through fromWireMap:. The optional shape key (protocol version 14) carries the wire-shape fingerprint that gates the Soil dialect.
"
Class {
	#name : 'PRCHelloMessage',
	#superclass : 'PRCWireObject',
	#instVars : [
		'version',
		'endpoint',
		'codecNames',
		'shape'
	],
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'instance creation' }
PRCHelloMessage class >> fromWireMap: aDictionary [
	"Answer a hello announcement from a bootstrap wire map, or nil when the
	map is not a hello. A peer predating codec negotiation sends no codecs
	key; its preference list is then empty, which keeps MessagePack. The
	shape key arrived with protocol version 14; older peers send none and
	their shape stays nil."

	( aDictionary isKindOf: Dictionary ) ifFalse: [ ^ nil ].
	( aDictionary at: 'kind' ifAbsent: [ nil ] ) = 'hello' ifFalse: [ ^ nil ].
	^ self
		version: ( aDictionary at: 'version' ifAbsent: [ nil ] )
		endpoint: ( aDictionary at: 'endpoint' ifAbsent: [ nil ] )
		codecNames: ( aDictionary at: 'codecs' ifAbsent: [ #(  ) ] )
		shape: ( aDictionary at: 'shape' ifAbsent: [ nil ] )
]

{ #category : 'instance creation' }
PRCHelloMessage class >> version: aVersion endpoint: anEndpointId codecNames: aCollection [

	^ self
		version: aVersion
		endpoint: anEndpointId
		codecNames: aCollection
		shape: nil
]

{ #category : 'instance creation' }
PRCHelloMessage class >> version: aVersion endpoint: anEndpointId codecNames: aCollection shape: aShape [

	^ self new
		version: aVersion;
		endpoint: anEndpointId;
		codecNames: aCollection asArray;
		shape: aShape;
		yourself
]

{ #category : 'accessing' }
PRCHelloMessage >> asWireMap [
	"Hello runs before codec negotiation, so this legacy MessagePack shape IS
	the bootstrap wire format: these keys plus the optional shape key that
	protocol version 14 peers add."

	| map |
	map := Dictionary newFrom: {
		  ('kind' -> 'hello').
		  ('version' -> self version).
		  ('endpoint' -> self endpoint).
		  ('codecs' -> self codecNames) }.
	self shape ifNotNil: [ :each | map at: 'shape' put: each ].
	^ map
]

{ #category : 'accessing' }
PRCHelloMessage >> codecNames [
	^ codecNames

]

{ #category : 'accessing' }
PRCHelloMessage >> codecNames: anObject [
	codecNames := anObject

]

{ #category : 'accessing' }
PRCHelloMessage >> endpoint [
	^ endpoint

]

{ #category : 'accessing' }
PRCHelloMessage >> endpoint: anObject [
	endpoint := anObject

]

{ #category : 'as yet unclassified' }
PRCHelloMessage >> isHello [
	^ true
]

{ #category : 'accessing' }
PRCHelloMessage >> shape [

	^ shape
]

{ #category : 'accessing' }
PRCHelloMessage >> shape: anObject [

	shape := anObject
]

{ #category : 'accessing' }
PRCHelloMessage >> version [
	^ version

]

{ #category : 'accessing' }
PRCHelloMessage >> version: anObject [
	version := anObject

]

{ #category : 'decoding' }
PRCHelloMessage >> wireValidatableValues [
	^ Array with: self version with: self endpoint with: self codecNames

]
