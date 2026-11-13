Class {
	#name : 'PRCDebugSessionHandle',
	#superclass : 'Object',
	#instVars : [
		'identifier',
		'connection',
		'requestId',
		'process',
		'context',
		'exception',
		'session',
		'boundary',
		'frames',
		'frameIds',
		'nextFrameId',
		'lock',
		'state',
		'debugService'
	],
	#category : 'PulsarRemoteRPC-Server',
	#package : 'PulsarRemoteRPC-Server'
}

{ #category : 'accessing' }
PRCDebugSessionHandle class >> on: aConnection request: anIdentifier process: aProcess context: aContext exception: anException boundary: aBoundary [
	^ self new
		initializeOn: aConnection request: anIdentifier process: aProcess context: aContext
		exception: anException boundary: aBoundary;
		yourself
]

{ #category : 'test' }
PRCDebugSessionHandle class >> probe: anObject [
	^ anObject
]

{ #category : 'accessing' }
PRCDebugSessionHandle >> capabilities [
	^ #( #inspect #proceed #terminate #stepOver #stepInto #stepThrough #restart #return )
]

{ #category : 'accessing' }
PRCDebugSessionHandle >> connection [
	^ connection
]

{ #category : 'accessing' }
PRCDebugSessionHandle >> contextAt: aFrameId [
	(aFrameId isInteger and: [ aFrameId > 0 ])
		ifFalse: [ self error: 'Invalid debug frame identifier' ].
	^ frames at: aFrameId ifAbsent: [ self error: 'Unknown or stale debug frame' ]
]

{ #category : 'accessing' }
PRCDebugSessionHandle >> contextsUpToBoundary [
	| current contexts |
	current := self topContext.
	contexts := OrderedCollection new.
	[ current notNil and: [ contexts size < self maxStackFrames ] ] whileTrue: [
		(current == boundary or: [ self isInternalFrame: current ])
			ifTrue: [ ^ contexts ].
		contexts add: current.
		current := current sender ].
	^ contexts
]

{ #category : 'accessing' }
PRCDebugSessionHandle >> exception [
	^ exception
]

{ #category : 'accessing' }
PRCDebugSessionHandle >> frameDescriptorFor: aContext index: anIndex [
	| id frame |
	id := frameIds at: aContext ifAbsent: [ self error: 'Unknown debug frame' ].
	frame := debugService frameFor: aContext index: anIndex.
	^ frame
		at: 'frameId' put: id;
		at: 'protocol' put: (self protocolNameOf: aContext);
		yourself
]

{ #category : 'accessing' }
PRCDebugSessionHandle >> frameValuesAt: aFrameId in: aConnection [
	| context index values method source |
	context := self contextAt: aFrameId.
	index := self indexOfContext: context.
	values := debugService
		valuesFor: context
		index: (index ifNil: [ 1 ])
		identifier: aFrameId printString
		in: aConnection.
	values removeKey: 'stopId' ifAbsent: [ nil ].
	values at: 'frameId' put: aFrameId.
	method := [ context method ] on: Error do: [ :ignored | nil ].
	source := [ method sourceCode ] on: Error do: [ :ignored | nil ].
	values at: 'source' put: source.
	values at: 'protocol' put: (self protocolNameOf: context).
	^ values
]

{ #category : 'accessing' }
PRCDebugSessionHandle >> identifier [
	^ identifier
]

{ #category : 'accessing' }
PRCDebugSessionHandle >> indexOfContext: aContext [
	^ self contextsUpToBoundary detectIndex: [ :each | each == aContext ] ifNone: [ nil ]
]

{ #category : 'accessing' }
PRCDebugSessionHandle >> initializeOn: aConnection request: anIdentifier process: aProcess context: aContext exception: anException boundary: aBoundary [
	identifier := UUID new asString.
	connection := aConnection.
	requestId := anIdentifier.
	process := aProcess.
	context := aContext.
	exception := anException.
	boundary := aBoundary.
	frames := Dictionary new.
	frameIds := IdentityDictionary new.
	nextFrameId := 0.
	lock := Mutex new.
	state := #live.
	debugService := PRCDebugService new.
	session := DebugSession named: 'Remote ' , anException class name
		on: aProcess
		startedAt: aContext.
	session exception: anException.
	^ self
]

{ #category : 'accessing' }
PRCDebugSessionHandle >> isInternalFrame: aContext [
	| method package |
	method := [ aContext method ] on: Error do: [ :ignored | nil ].
	method ifNil: [ ^ false ].
	package := [ method methodClass package name asString ] on: Error do: [ :ignored | '' ].
	^ package beginsWith: 'PulsarRemoteRPC'
]

{ #category : 'accessing' }
PRCDebugSessionHandle >> isLive [
	^ state = #live
]

{ #category : 'Protocol (accessing) - 32 selector(s)' }
PRCDebugSessionHandle >> maxStackFrames [
	^ PRCDebugService maxStackFrames
]

{ #category : 'Protocol (accessing) - 31 selector(s)' }
PRCDebugSessionHandle >> performStep: aBlock frame: aFrameId [
	^ lock critical: [
		| context |
		self requireLive.
		context := self contextAt: aFrameId.
		aBlock value: context.
		self stackPageFrom: 1 count: PRCDebugService maxStackPageItems ]
]

{ #category : 'accessing' }
PRCDebugSessionHandle >> proceed [
	| shouldResume |
	shouldResume := lock critical: [
		state = #live
			ifTrue: [ state := #proceeded. true ]
			ifFalse: [ false ] ].
	shouldResume ifFalse: [ self error: 'Remote debug session is no longer live' ].
	self unregister.
	session resume.
	^ true
]

{ #category : 'accessing' }
PRCDebugSessionHandle >> process [
	^ process
]

{ #category : 'accessing' }
PRCDebugSessionHandle >> protocolNameOf: aContext [
	^ [ aContext method protocolName asString ] on: Error do: [ :ignored | nil ]
]

{ #category : 'accessing' }
PRCDebugSessionHandle >> rebuildFrameMaps: aCollection [
	| identities |
	identities := IdentityDictionary new.
	frames := Dictionary new.
	aCollection do: [ :each |
		| id |
		id := frameIds at: each ifAbsent: [ nextFrameId := nextFrameId + 1 ].
		identities at: each put: id.
		frames at: id put: each ].
	frameIds := identities
]

{ #category : 'accessing' }
PRCDebugSessionHandle >> requestId [
	^ requestId
]

{ #category : 'accessing' }
PRCDebugSessionHandle >> requireLive [
	state = #live ifFalse: [ self error: 'Remote debug session is no longer live' ]
]

{ #category : 'accessing' }
PRCDebugSessionHandle >> restartFrame: aFrameId [
	^ self performStep: [ :context | session restart: context ] frame: aFrameId
]

{ #category : 'Protocol (accessing) - 30 selector(s)' }
PRCDebugSessionHandle >> returnExpression: aString frame: aFrameId [
	^ lock critical: [
		| context value |
		self requireLive.
		(aString isString and: [ aString isEmpty not ])
			ifFalse: [ self error: 'Expected a return value expression' ].
		context := self contextAt: aFrameId.
		value := session class compiler
			source: aString;
			context: context;
			evaluate.
		session returnValue: value from: context.
		self stackPageFrom: 1 count: PRCDebugService maxStackPageItems ]
]

{ #category : 'accessing' }
PRCDebugSessionHandle >> session [
	^ session
]

{ #category : 'accessing' }
PRCDebugSessionHandle >> shutdown [
	| wasLive |
	wasLive := lock critical: [
		state = #live
			ifTrue: [ state := #terminated. true ]
			ifFalse: [ false ] ].
	wasLive ifTrue: [ [ session terminate ] on: Error do: [ :ignored | nil ] ].
	^ wasLive
]

{ #category : 'accessing' }
PRCDebugSessionHandle >> stackPageFrom: start count: count [
	| contexts page index |
	self requireLive.
	(start isInteger and: [ start >= 1 ])
		ifFalse: [ self error: 'Invalid debug stack start' ].
	(count isInteger and: [ count > 0 ])
		ifFalse: [ self error: 'Invalid debug stack count' ].
	contexts := self contextsUpToBoundary.
	self rebuildFrameMaps: contexts.
	page := OrderedCollection new.
	index := start.
	[ index <= contexts size and: [ page size < count ] ] whileTrue: [
		page add: (self frameDescriptorFor: (contexts at: index) index: index).
		index := index + 1 ].
	^ Dictionary newFrom: {
		'sessionId' -> identifier.
		'items' -> page asArray.
		'start' -> start.
		'next' -> index.
		'done' -> (index > contexts size).
		'total' -> contexts size.
		'exited' -> contexts isEmpty }
]

{ #category : 'accessing' }
PRCDebugSessionHandle >> startedParameters [
	| method |
	method := [ context method ] on: Error do: [ :ignored | nil ].
	^ Dictionary newFrom: {
		'sessionId' -> identifier.
		'requestId' -> requestId.
		'class' -> ([ method methodClass instanceSide name asString ] on: Error do: [ :ignored | '' ]).
		'selector' -> ([ method selector asString ] on: Error do: [ :ignored | '' ]).
		'message' -> ([ exception messageText asString ] on: Error do: [ :ignored | exception class name asString ]).
		'capabilities' -> self capabilities }
]

{ #category : 'stepping' }
PRCDebugSessionHandle >> stepInto: aFrameId [
	"Match the local debugger: enter quick methods so the step lands on the first visible bytecode."
	^ self performStep: [ :context |
		context stepIntoQuickMethod: true.
		[ session stepInto: context ] ensure: [ context stepIntoQuickMethod: false ] ]
		frame: aFrameId
]

{ #category : 'accessing' }
PRCDebugSessionHandle >> stepOver: aFrameId [
	^ self performStep: [ :context | session stepOver: context ] frame: aFrameId
]

{ #category : 'accessing' }
PRCDebugSessionHandle >> stepThrough: aFrameId [
	^ self performStep: [ :context | session stepThrough: context ] frame: aFrameId
]

{ #category : 'accessing' }
PRCDebugSessionHandle >> terminate [
	| request |
	request := lock critical: [
		state = #live
			ifTrue: [ state := #terminated. requestId ]
			ifFalse: [ nil ] ].
	request ifNil: [ ^ false ].
	self unregister.
	[ session terminate ] on: Error do: [ :ignored | nil ].
	[ request ifNotNil: [
		connection
			sendError: 'Remote debug session terminated'
			code: 'DebugTerminated'
			request: request ] ] on: Error do: [ :ignored | nil ].
	^ true
]

{ #category : 'accessing' }
PRCDebugSessionHandle >> topContext [
	^ session interruptedContext
]

{ #category : 'accessing' }
PRCDebugSessionHandle >> unregister [
	connection ifNotNil: [ connection removeDebugSession: self ]
]
