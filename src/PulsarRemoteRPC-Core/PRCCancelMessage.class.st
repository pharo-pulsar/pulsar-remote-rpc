"
I ask the peer to suppress the queued or running reply to identifier (legacy wire kind 3).
"
Class {
	#name : 'PRCCancelMessage',
	#superclass : 'PRCWireMessage',
	#instVars : [
		'identifier'
	],
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'accessing' }
PRCCancelMessage class >> fromWireMap: aDictionary [

	^ self id: (aDictionary at: 'id' ifAbsent: [ nil ])
]

{ #category : 'instance creation' }
PRCCancelMessage class >> id: anIdentifier [

	^ self basicNew
		  identifier: anIdentifier;
		  yourself
]

{ #category : 'accessing' }
PRCCancelMessage >> asWireMap [

	^ Dictionary newFrom: {
			  ('t' -> 3).
			  ('id' -> self identifier) }
]

{ #category : 'wire' }
PRCCancelMessage >> handleIncoming: aConnection [
	aConnection handleCancel: self

]

{ #category : 'accessing' }
PRCCancelMessage >> identifier [
	^ identifier
]

{ #category : 'accessing' }
PRCCancelMessage >> identifier: anObject [
	identifier := anObject
]

{ #category : 'decoding' }
PRCCancelMessage >> validateForDispatch [

	self identifier isInteger ifFalse: [ PRCMessageError signal: 'Invalid RPC cancellation ID' ].
	self identifier > 0 ifFalse: [ PRCMessageError signal: 'Invalid RPC cancellation ID' ]
]
