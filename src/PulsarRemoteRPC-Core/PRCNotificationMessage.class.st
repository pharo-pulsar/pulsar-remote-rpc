"
I am a one-way notification with no pending call and no reply (legacy wire kind 2).
"
Class {
	#name : 'PRCNotificationMessage',
	#superclass : 'PRCWireMessage',
	#instVars : [
		'method',
		'parameters',
		'depth',
		'lane'
	],
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'accessing' }
PRCNotificationMessage class >> fromWireMap: aDictionary [

	| method |
	method := aDictionary at: 'm'.
	method isString ifFalse: [ PRCMessageError signal: 'Invalid RPC method name' ].
	^ self
		  method: method
		  parameters: (aDictionary at: 'p' ifAbsent: [ nil ])
		  depth: (aDictionary at: 'depth' ifAbsent: [ 0 ])
		  lane: (aDictionary at: 'lane' ifAbsent: [ 'interactive' ])
]

{ #category : 'instance creation' }
PRCNotificationMessage class >> method: aString parameters: parameters depth: depth lane: lane [

	^ self basicNew
		  method: aString;
		  parameters: parameters;
		  depth: depth;
		  lane: lane;
		  yourself
]

{ #category : 'accessing' }
PRCNotificationMessage >> asWireMap [

	^ Dictionary newFrom: {
			  ('t' -> 2).
			  ('m' -> self method).
			  ('p' -> self parameters).
			  ('depth' -> self depth).
			  ('lane' -> self lane) }
]

{ #category : 'accessing' }
PRCNotificationMessage >> depth [
	^ depth
]

{ #category : 'accessing' }
PRCNotificationMessage >> depth: anObject [
	depth := anObject
]

{ #category : 'encoding' }
PRCNotificationMessage >> encodeWirePayloadsWith: aBlock [

	self parameters: (aBlock value: self parameters)
]

{ #category : 'wire' }
PRCNotificationMessage >> handleIncoming: aConnection [
	aConnection handleNotification: self

]

{ #category : 'accessing' }
PRCNotificationMessage >> lane [
	^ lane
]

{ #category : 'accessing' }
PRCNotificationMessage >> lane: anObject [
	lane := anObject
]

{ #category : 'scheduling' }
PRCNotificationMessage >> matchesCancellation: identifier [
	"A notification has no pending call to cancel."

	^ false

]

{ #category : 'accessing' }
PRCNotificationMessage >> method [
	^ method
]

{ #category : 'accessing' }
PRCNotificationMessage >> method: anObject [
	method := anObject
]

{ #category : 'accessing' }
PRCNotificationMessage >> parameters [
	^ parameters
]

{ #category : 'accessing' }
PRCNotificationMessage >> parameters: anObject [
	parameters := anObject
]

{ #category : 'scheduling' }
PRCNotificationMessage >> runFor: aConnection [
	aConnection runScheduledNotification: self

]

{ #category : 'scheduling' }
PRCNotificationMessage >> trackActiveIn: aScheduler [
	"Nothing to follow for cancellation."

	^ nil

]

{ #category : 'scheduling' }
PRCNotificationMessage >> trackedCallIdentifier [
	"No pending call is tracked for a notification."

	^ nil

]

{ #category : 'decoding' }
PRCNotificationMessage >> validateForDispatch [

	self method isString ifFalse: [ PRCMessageError signal: 'Invalid RPC method name' ].
	((self depth isInteger and: [ self depth between: 0 and: 128 ]) and: [ self lane = 'interactive' or: [ self lane = 'bulk' ] ])
		ifFalse: [ PRCMessageError signal: 'Invalid RPC scheduling fields' ]
]

{ #category : 'decoding' }
PRCNotificationMessage >> wireValidatableValues [

	^ Array with: self parameters
]
