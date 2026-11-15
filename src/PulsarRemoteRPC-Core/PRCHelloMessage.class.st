"
I am the RPC handshake announcement. Hello crosses the socket before codec negotiation, so my wire form stays the pinned legacy MessagePack map shape; typed consumers reach me through fromWireMap:.
"
Class {
	#name : 'PRCHelloMessage',
	#superclass : 'PRCWireObject',
	#instVars : [
		'version',
		'endpoint',
		'codecNames'
	],
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'instance creation' }
PRCHelloMessage class >> fromWireMap: aDictionary [
	"Answer a hello announcement from a bootstrap wire map, or nil when the
	 map is not a hello. A peer predating codec negotiation sends no codecs
	 key; its preference list is then empty, which keeps MessagePack."

	( aDictionary isKindOf: Dictionary ) ifFalse: [ ^ nil ].
	( aDictionary at: 'kind' ifAbsent: [ nil ] ) = 'hello' ifFalse: [ ^ nil ].
	^ self
		version: ( aDictionary at: 'version' ifAbsent: [ nil ] )
		endpoint: ( aDictionary at: 'endpoint' ifAbsent: [ nil ] )
		codecNames: ( aDictionary at: 'codecs' ifAbsent: [ #(  ) ] )

]

{ #category : 'instance creation' }
PRCHelloMessage class >> version: aVersion endpoint: anEndpointId codecNames: aCollection [
	^ self new
		version: aVersion;
		endpoint: anEndpointId;
		codecNames: aCollection asArray;
		yourself

]

{ #category : 'accessing' }
PRCHelloMessage >> asWireMap [
	"Hello runs before codec negotiation, so this legacy MessagePack shape IS
	 the bootstrap wire format: exactly these keys."

	^ Dictionary newFrom: {
		  ('kind' -> 'hello').
		  ('version' -> self version).
		  ('endpoint' -> self endpoint).
		  ('codecs' -> self codecNames) }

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
