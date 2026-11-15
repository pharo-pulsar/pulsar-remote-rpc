"
I am a failure answer (legacy wire kind 1 with ok false). failureId and failureOwner locate the parked failure in the owning image; they are nil when this image keeps no failure context.
"
Class {
	#name : 'PRCFailureMessage',
	#superclass : 'PRCWireMessage',
	#instVars : [
		'identifier',
		'code',
		'message',
		'failureId',
		'failureOwner'
	],
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'accessing' }
PRCFailureMessage class >> fromWireMap: aDictionary [

	| error |
	error := aDictionary at: 'e' ifAbsent: [ Dictionary new ].
	^ self
		  id: (aDictionary at: 'id' ifAbsent: [ nil ])
		  code: (error at: 'code' ifAbsent: [ nil ])
		  message: (error at: 'message' ifAbsent: [ nil ])
		  failureId: (error at: 'failureId' ifAbsent: [ nil ])
		  failureOwner: (error at: 'failureOwner' ifAbsent: [ nil ])
]

{ #category : 'instance creation' }
PRCFailureMessage class >> id: anIdentifier code: code message: messageText failureId: aFailureId failureOwner: anOwner [

	^ self basicNew
		  identifier: anIdentifier;
		  code: code;
		  message: messageText;
		  failureId: aFailureId;
		  failureOwner: anOwner;
		  yourself
]

{ #category : 'accessing' }
PRCFailureMessage >> asWireMap [

	^ Dictionary newFrom: {
			  ('t' -> 1).
			  ('id' -> self identifier).
			  ('ok' -> false).
			  ('e' -> (Dictionary newFrom: {
					    ('code' -> self code).
					    ('message' -> self message).
					    ('failureId' -> self failureId).
					    ('failureOwner' -> self failureOwner) })) }
]

{ #category : 'accessing' }
PRCFailureMessage >> code [
	^ code
]

{ #category : 'accessing' }
PRCFailureMessage >> code: anObject [
	code := anObject
]

{ #category : 'accessing' }
PRCFailureMessage >> failureId [
	^ failureId
]

{ #category : 'accessing' }
PRCFailureMessage >> failureId: anObject [
	failureId := anObject
]

{ #category : 'accessing' }
PRCFailureMessage >> failureOwner [
	^ failureOwner
]

{ #category : 'accessing' }
PRCFailureMessage >> failureOwner: anObject [
	failureOwner := anObject
]

{ #category : 'wire' }
PRCFailureMessage >> handleIncoming: aConnection [
	aConnection handleFailure: self

]

{ #category : 'accessing' }
PRCFailureMessage >> identifier [
	^ identifier
]

{ #category : 'accessing' }
PRCFailureMessage >> identifier: anObject [
	identifier := anObject
]

{ #category : 'accessing' }
PRCFailureMessage >> message [
	^ message
]

{ #category : 'accessing' }
PRCFailureMessage >> message: anObject [
	message := anObject
]
