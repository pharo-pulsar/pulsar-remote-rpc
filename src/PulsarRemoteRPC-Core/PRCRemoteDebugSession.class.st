Class {
	#name : 'PRCRemoteDebugSession',
	#superclass : 'Object',
	#instVars : [
		'identifier',
		'connection',
		'capabilities',
		'requestId',
		'label',
		'className',
		'selector',
		'message',
		'frames',
		'ended'
	],
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'instance creation' }
PRCRemoteDebugSession class >> on: parameters connection: aConnection [
	^ self new
		initializeOn: parameters connection: aConnection;
		yourself
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> buildFramesFrom: aCollection [
	| built |
	built := aCollection collect: [ :each | PRCRemoteContext on: self descriptor: each ].
	built doWithIndex: [ :each :position |
		position < built size ifTrue: [ each next: (built at: position + 1) ] ].
	^ built
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> capabilities [
	^ capabilities
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> className [
	^ className
]

{ #category : 'operations' }
PRCRemoteDebugSession >> clear [
	self markEnded
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> connection [
	^ connection
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> fetchFrames [
	| result items all start done |
	all := OrderedCollection new.
	start := 1.
	done := false.
	[ done ] whileFalse: [
		result := self sessionCall: 'Debug.sessionStack'
			with: (Dictionary newFrom: { 'start' -> start. 'count' -> 32 }).
		items := result at: 'items' ifAbsent: [ #() ].
		all addAll: items.
		start := result at: 'next' ifAbsent: [ start + items size ].
		done := (result at: 'done' ifAbsent: [ true ]) or: [ items isEmpty ] ].
	^ self buildFramesFrom: all
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> frameValuesAt: aFrameId [
	^ self sessionCall: 'Debug.sessionFrame'
		with: (Dictionary newFrom: { 'frameId' -> aFrameId })
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> frames [
	^ ended
		ifTrue: [ frames ifNil: [ #() ] ]
		ifFalse: [ frames ifNil: [ frames := self fetchFrames ] ]
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> identifier [
	^ identifier
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> includesCapability: aSymbol [
	^ capabilities includes: aSymbol
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> initializeOn: parameters connection: aConnection [
	connection := aConnection.
	identifier := parameters at: 'sessionId' ifAbsent: [ nil ].
	requestId := parameters at: 'requestId' ifAbsent: [ nil ].
	capabilities := parameters at: 'capabilities' ifAbsent: [ #() ].
	className := parameters at: 'class' ifAbsent: [ '' ].
	selector := parameters at: 'selector' ifAbsent: [ '' ].
	message := parameters at: 'message' ifAbsent: [ '' ].
	label := 'Remote: ' , className , '>>' , selector.
	ended := false.
	frames := nil.
	^ self
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> interruptedContext [
	^ self frames ifEmpty: [ nil ] ifNotEmpty: [ :each | each first ]
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> isContextPostMortem: aContext [
	^ false
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> isLive [
	^ ended not
]

{ #category : 'lifecycle' }
PRCRemoteDebugSession >> markEnded [
	ended := true.
	frames := #().
	^ self
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> message [
	^ message
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> name [
	^ label
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> openDebugger [
	"Open the Pulsar debugger on this live remote session. Callers on a non-UI process should defer."
	| application |
	application := PulsarApplication running ifNil: [ PulsarApplication new ].
	^ (PRCRemoteDebugger newApplication: application)
		session: self;
		open;
		yourself
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> printOn: aStream [
	aStream nextPutAll: 'PRCLiveDebugSession(' , identifier printString , ')'
]

{ #category : 'operations' }
PRCRemoteDebugSession >> proceed [
	[ self sessionCall: 'Debug.sessionProceed' with: #() ]
		on: Error do: [ :ignored | nil ].
	self markEnded.
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> refreshFrames [
	ended
		ifTrue: [ frames := #() ]
		ifFalse: [ frames := nil ].
	^ self
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> requestId [
	^ requestId
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> restart: aContext [
	self sessionCall: 'Debug.sessionRestart'
		with: (Dictionary newFrom: { 'frameId' -> aContext frameId }).
	self refreshFrames.
	^ self
]

{ #category : 'operations' }
PRCRemoteDebugSession >> returnExpression: aString from: aContext [
	self sessionCall: 'Debug.sessionReturn'
		with: ( Dictionary newFrom: { 'frameId' -> aContext frameId. 'expression' -> aString } ).
	self markEnded
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> selectedCodeRangeForContext: aContext [
	| start end |
	start := aContext sourceStart.
	end := aContext sourceEnd.
	(start isInteger and: [ end isInteger and: [ end >= start ] ])
		ifFalse: [ ^ nil ].
	^ start to: end
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> selector [
	^ selector
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> sessionCall: aMethod with: aDictionary [
	| parameters |
	self isLive ifFalse: [ self error: 'Remote debug session is no longer live' ].
	parameters := Dictionary new.
	parameters at: 'sessionId' put: identifier.
	aDictionary keysAndValuesDo: [ :key :value | parameters at: key put: value ].
	^ [ connection call: aMethod with: parameters timeoutMilliseconds: 15000 ]
		on: Error
		do: [ :error |
			ended := true.
			error pass ]
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> stack [
	^ self frames
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> stepInto: aContext [
	self sessionCall: 'Debug.sessionStepInto'
		with: (Dictionary newFrom: { 'frameId' -> aContext frameId }).
	self refreshFrames.
	^ self
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> stepOver: aContext [
	self sessionCall: 'Debug.sessionStepOver'
		with: (Dictionary newFrom: { 'frameId' -> aContext frameId }).
	self refreshFrames.
	^ self
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> stepThrough: aContext [
	self sessionCall: 'Debug.sessionStepThrough'
		with: (Dictionary newFrom: { 'frameId' -> aContext frameId }).
	self refreshFrames.
	^ self
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> supportsStepping [
	^ self includesCapability: #stepOver
]

{ #category : 'operations' }
PRCRemoteDebugSession >> terminate [
	( ended not and: [ connection notNil ] ) ifTrue: [
		[ self sessionCall: 'Debug.sessionTerminate' with: #() ]
			on: Error do: [ :ignored | nil ] ].
	self markEnded
]
