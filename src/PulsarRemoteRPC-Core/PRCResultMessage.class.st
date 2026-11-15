"
I am the successful answer to a request (legacy wire kind 1 with ok true).
"
Class {
	#name : 'PRCResultMessage',
	#superclass : 'PRCWireMessage',
	#instVars : [
		'identifier',
		'value'
	],
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'accessing' }
PRCResultMessage class >> fromWireMap: aDictionary [

	^ self id: (aDictionary at: 'id' ifAbsent: [ nil ]) value: (aDictionary at: 'r' ifAbsent: [ nil ])
]

{ #category : 'instance creation' }
PRCResultMessage class >> id: anIdentifier value: anObject [

	^ self basicNew
		  identifier: anIdentifier;
		  value: anObject;
		  yourself
]

{ #category : 'accessing' }
PRCResultMessage >> asWireMap [

	^ Dictionary newFrom: {
			  ('t' -> 1).
			  ('id' -> self identifier).
			  ('ok' -> true).
			  ('r' -> self value) }
]

{ #category : 'encoding' }
PRCResultMessage >> encodeWirePayloadsWith: aBlock [

	self value: (aBlock value: self value)
]

{ #category : 'wire' }
PRCResultMessage >> handleIncoming: aConnection [
	aConnection handleResult: self

]

{ #category : 'accessing' }
PRCResultMessage >> identifier [
	^ identifier
]

{ #category : 'accessing' }
PRCResultMessage >> identifier: anObject [
	identifier := anObject
]

{ #category : 'accessing' }
PRCResultMessage >> value [
	^ value
]

{ #category : 'accessing' }
PRCResultMessage >> value: anObject [
	value := anObject
]

{ #category : 'decoding' }
PRCResultMessage >> wireValidatableValues [

	^ Array with: self value
]
