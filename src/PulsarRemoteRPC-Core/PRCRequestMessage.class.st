"
I am a request awaiting an answer (legacy wire kind 0). hold asks the answering image to park a failed call; debug asks it to open a live debug session.
"
Class {
	#name : 'PRCRequestMessage',
	#superclass : 'PRCWireMessage',
	#instVars : [
		'identifier',
		'method',
		'parameters',
		'depth',
		'lane',
		'hold',
		'debug'
	],
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'accessing' }
PRCRequestMessage class >> fromWireMap: aDictionary [

	| method |
	method := aDictionary at: 'm'.
	method isString ifFalse: [ PRCMessageError signal: 'Invalid RPC method name' ].
	^ self
		  id: (aDictionary at: 'id' ifAbsent: [ nil ])
		  method: method
		  parameters: (aDictionary at: 'p' ifAbsent: [ nil ])
		  depth: (aDictionary at: 'depth' ifAbsent: [ 0 ])
		  lane: (aDictionary at: 'lane' ifAbsent: [ 'interactive' ])
		  hold: (aDictionary at: 'hold' ifAbsent: [ nil ])
		  debug: (aDictionary at: 'debug' ifAbsent: [ false ])
]

{ #category : 'instance creation' }
PRCRequestMessage class >> id: anIdentifier method: aString parameters: parameters depth: depth lane: lane hold: holdMilliseconds debug: debug [

	^ self basicNew
		  identifier: anIdentifier;
		  method: aString;
		  parameters: parameters;
		  depth: depth;
		  lane: lane;
		  hold: holdMilliseconds;
		  debug: debug;
		  yourself
]

{ #category : 'accessing' }
PRCRequestMessage >> asWireMap [

	^ Dictionary newFrom: {
			  ('t' -> 0).
			  ('id' -> self identifier).
			  ('m' -> self method).
			  ('p' -> self parameters).
			  ('lane' -> self lane).
			  ('depth' -> self depth).
			  ('hold' -> self hold).
			  ('debug' -> self debug) }
]

{ #category : 'accessing' }
PRCRequestMessage >> debug [
	^ debug
]

{ #category : 'accessing' }
PRCRequestMessage >> debug: anObject [
	debug := anObject
]

{ #category : 'accessing' }
PRCRequestMessage >> depth [
	^ depth
]

{ #category : 'accessing' }
PRCRequestMessage >> depth: anObject [
	depth := anObject
]

{ #category : 'encoding' }
PRCRequestMessage >> encodeWirePayloadsWith: aBlock [

	self parameters: (aBlock value: self parameters)
]

{ #category : 'wire' }
PRCRequestMessage >> handleIncoming: aConnection [
	aConnection handleRequest: self

]

{ #category : 'accessing' }
PRCRequestMessage >> hold [
	^ hold
]

{ #category : 'accessing' }
PRCRequestMessage >> hold: anObject [
	hold := anObject
]

{ #category : 'accessing' }
PRCRequestMessage >> identifier [
	^ identifier
]

{ #category : 'accessing' }
PRCRequestMessage >> identifier: anObject [
	identifier := anObject
]

{ #category : 'accessing' }
PRCRequestMessage >> lane [
	^ lane
]

{ #category : 'accessing' }
PRCRequestMessage >> lane: anObject [
	lane := anObject
]

{ #category : 'scheduling' }
PRCRequestMessage >> matchesCancellation: identifier [
	^ self identifier = identifier

]

{ #category : 'accessing' }
PRCRequestMessage >> method [
	^ method
]

{ #category : 'accessing' }
PRCRequestMessage >> method: anObject [
	method := anObject
]

{ #category : 'accessing' }
PRCRequestMessage >> parameters [
	^ parameters
]

{ #category : 'accessing' }
PRCRequestMessage >> parameters: anObject [
	parameters := anObject
]

{ #category : 'scheduling' }
PRCRequestMessage >> runFor: aConnection [
	aConnection runScheduledRequest: self

]

{ #category : 'scheduling' }
PRCRequestMessage >> trackActiveIn: aScheduler [
	aScheduler registerActiveIdentifier: self identifier

]

{ #category : 'scheduling' }
PRCRequestMessage >> trackedCallIdentifier [
	^ self identifier

]

{ #category : 'decoding' }
PRCRequestMessage >> validateForDispatch [

	self method isString ifFalse: [ PRCMessageError signal: 'Invalid RPC method name' ].
	((self depth isInteger and: [ self depth between: 0 and: 128 ]) and: [ self lane = 'interactive' or: [ self lane = 'bulk' ] ])
		ifFalse: [ PRCMessageError signal: 'Invalid RPC scheduling fields' ].
	(self hold isNil or: [ self hold isInteger and: [ self hold > 0 ] ]) ifFalse: [ PRCMessageError signal: 'Invalid RPC hold' ].
	(self debug == true or: [ self debug == false ]) ifFalse: [ PRCMessageError signal: 'Invalid RPC debug flag' ]
]

{ #category : 'decoding' }
PRCRequestMessage >> wireValidatableValues [

	^ Array with: self parameters
]
