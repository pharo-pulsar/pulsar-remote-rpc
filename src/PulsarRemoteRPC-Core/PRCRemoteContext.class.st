Class {
	#name : 'PRCRemoteContext',
	#superclass : 'Object',
	#instVars : [
		'session',
		'frameId',
		'index',
		'className',
		'side',
		'selector',
		'isBlock',
		'pc',
		'sourceStart',
		'sourceEnd',
		'line',
		'protocol',
		'next',
		'values',
		'methodClass'
	],
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'instance creation' }
PRCRemoteContext class >> on: aSession descriptor: aDictionary [
	^ self new
		initializeOn: aSession descriptor: aDictionary;
		yourself
]

{ #category : 'accessing' }
PRCRemoteContext >> activeHome [
	^ self metadata at: #activeHome ifAbsent: [ nil ]
]

{ #category : 'accessing' }
PRCRemoteContext >> activeHome: aContext [
	self metadata at: #activeHome put: aContext
]

{ #category : 'accessing' }
PRCRemoteContext >> argumentEntries [
	^ self frameValues at: 'arguments' ifAbsent: [ #() ]
]

{ #category : 'accessing' }
PRCRemoteContext >> arguments [
	^ self argumentEntries collect: [ :each | each at: 'value' ]
]

{ #category : 'accessing' }
PRCRemoteContext >> className [
	^ className
]

{ #category : 'accessing' }
PRCRemoteContext >> frameId [
	^ frameId
]

{ #category : 'accessing' }
PRCRemoteContext >> frameValues [
	"Stale frame views can finish queued updates after their session ends."
	| cached values |

	cached := self metadata at: #frameValues ifAbsent: [ nil ].
	cached ifNotNil: [ ^ cached ].
	session isLive ifFalse: [ ^ Dictionary new ].
	values := [ session frameValuesAt: frameId ]
		on: PRCConnectionClosed , PRCLocalConnectionClosed , PRCDebugSessionNotLive
		do: [ :e | Dictionary new ].
	values ifNil: [ values := Dictionary new ].
	self metadata at: #frameValues put: values.
	^ values
]

{ #category : 'accessing' }
PRCRemoteContext >> home [
	^ isBlock ifTrue: [ self activeHome ifNil: [ self ] ] ifFalse: [ self ]
]

{ #category : 'accessing' }
PRCRemoteContext >> homeFrameId [
	^ self metadata at: #homeFrameId ifAbsent: [ nil ]
]

{ #category : 'accessing' }
PRCRemoteContext >> index [
	^ index
]

{ #category : 'initialization' }
PRCRemoteContext >> initializeOn: aSession descriptor: aDictionary [
	session := aSession.
	frameId := aDictionary at: 'frameId' ifAbsent: [ nil ].
	index := aDictionary at: 'index' ifAbsent: [ nil ].
	className := aDictionary at: 'class' ifAbsent: [ '' ].
	side := aDictionary at: 'side' ifAbsent: [ 'instance' ].
	selector := aDictionary at: 'selector' ifAbsent: [ '' ].
	isBlock := aDictionary at: 'block' ifAbsent: [ false ].
	pc := aDictionary at: 'pc' ifAbsent: [ nil ].
	sourceStart := aDictionary at: 'sourceStart' ifAbsent: [ nil ].
	sourceEnd := aDictionary at: 'sourceEnd' ifAbsent: [ nil ].
	line := aDictionary at: 'line' ifAbsent: [ nil ].
	protocol := aDictionary at: 'protocol' ifAbsent: [ nil ].
	values := Dictionary new.
	values at: #homeFrameId put: ( aDictionary at: 'homeFrameId' ifAbsent: [ nil ] )
]

{ #category : 'accessing' }
PRCRemoteContext >> isBlockContext [
	^ isBlock
]

{ #category : 'accessing' }
PRCRemoteContext >> isDead [
	^ false
]

{ #category : 'accessing' }
PRCRemoteContext >> line [
	^ line
]

{ #category : 'accessing' }
PRCRemoteContext >> metadata [
	^ values ifNil: [ values := Dictionary new ]
]

{ #category : 'accessing' }
PRCRemoteContext >> method [
	"The executing method may be a DoIt or no longer installed in its class."

	^ self metadata at: #method ifAbsentPut: [
		| reference remote |

		reference := self frameValues at: 'method' ifAbsent: [ nil ].
		reference ifNotNil: [
			remote := session connection objectFor: reference.
			PRCRemoteMethod on: self remote: remote ] ]
]

{ #category : 'accessing' }
PRCRemoteContext >> methodClass [
	"Resolve the peer class facade lazily; class-side frames use the metaclass facade."
	| facade |
	methodClass ifNotNil: [ ^ methodClass ].
	facade := session connection
		remoteClassNamed: className
		ifAbsent: [
			session connection objectFor: ( session connection
				call: 'Classes.resolve'
				with: className
				timeoutMilliseconds: 5000 ) ].
	facade ifNil: [ ^ nil ].
	methodClass := self side = 'class'
		ifTrue: [ facade classSide ]
		ifFalse: [ facade ].
	^ methodClass
]

{ #category : 'accessing' }
PRCRemoteContext >> next [
	^ next
]

{ #category : 'accessing' }
PRCRemoteContext >> next: aContext [
	next := aContext
]

{ #category : 'accessing' }
PRCRemoteContext >> pc [
	^ pc
]

{ #category : 'private' }
PRCRemoteContext >> prcCachedSourceCode [
	| values |

	values := self metadata at: #frameValues ifAbsent: [ nil ].
	^ values ifNotNil: [ values at: 'source' ifAbsent: [ nil ] ]
]

{ #category : 'private' }
PRCRemoteContext >> prcMethodPrintString [

	^ self className ,
		(self side = 'class' ifTrue: [ ' class' ] ifFalse: [ '' ]) ,
		'>>' , self selector asString
]

{ #category : 'accessing' }
PRCRemoteContext >> printOn: aStream [
	aStream nextPutAll: self printString
]

{ #category : 'printing' }
PRCRemoteContext >> printStackTraceOn: aStream [
	"Print this frame and its senders using the session's frame chain."
	| frame |
	frame := self.
	[ frame notNil ] whileTrue: [
		aStream nextPutAll: frame printString.
		aStream cr.
		frame := frame sender ]
]

{ #category : 'accessing' }
PRCRemoteContext >> printString [
	| text |
	text := className , '>>' , selector.
	^ isBlock
		ifTrue: [ '[] in ' , text ]
		ifFalse: [ text ]
]

{ #category : 'accessing' }
PRCRemoteContext >> protocol [
	^ protocol
]

{ #category : 'accessing' }
PRCRemoteContext >> receiver [
	^ self frameValues at: 'receiver' ifAbsent: [ nil ]
]

{ #category : 'accessing' }
PRCRemoteContext >> selectedCodeRange [
	| start end |
	start := sourceStart.
	end := sourceEnd.
	(start isInteger and: [ end isInteger and: [ end >= start ] ])
		ifFalse: [ ^ nil ].
	^ start to: end
]

{ #category : 'accessing' }
PRCRemoteContext >> selector [
	^ selector
]

{ #category : 'accessing' }
PRCRemoteContext >> sender [
	^ next
]

{ #category : 'accessing' }
PRCRemoteContext >> side [
	^ side
]

{ #category : 'accessing' }
PRCRemoteContext >> sourceCode [
	^ self frameValues at: 'source' ifAbsent: [ nil ]
]

{ #category : 'accessing' }
PRCRemoteContext >> sourceEnd [
	^ sourceEnd
]

{ #category : 'accessing' }
PRCRemoteContext >> sourceStart [
	^ sourceStart
]

{ #category : 'accessing' }
PRCRemoteContext >> stack [
	^ session frames
]

{ #category : 'accessing' }
PRCRemoteContext >> stackPtr [
	^ 0
]

{ #category : 'accessing' }
PRCRemoteContext >> tempNamed: aName [
	| entries |
	entries := self argumentEntries , self temporaryEntries.
	^ (entries detect: [ :each | (each at: 'name') asString = aName asString ] ifNone: [ nil ])
		ifNil: [ PRCDebugTargetUnknown signal: 'Unknown remote temporary: ' , aName asString ]
		ifNotNil: [ :entry | entry at: 'value' ifAbsent: [ nil ] ]
]

{ #category : 'accessing' }
PRCRemoteContext >> temporaryEntries [
	^ self frameValues at: 'temporaries' ifAbsent: [ #() ]
]

{ #category : 'accessing' }
PRCRemoteContext >> temporaryVariableNames [
	^ (self argumentEntries collect: [ :each | each at: 'name' ])
		, (self temporaryEntries collect: [ :each | each at: 'name' ])
]

{ #category : 'accessing' }
PRCRemoteContext >> top [
	^ nil
]
