Class {
	#name : 'PRCDebugSession',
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
PRCDebugSession class >> on: aConnection request: anIdentifier process: aProcess context: aContext exception: anException boundary: aBoundary [
	^ self new
		initializeOn: aConnection request: anIdentifier process: aProcess context: aContext
		exception: anException boundary: aBoundary;
		yourself
]

{ #category : 'test' }
PRCDebugSession class >> probe: anObject [
	^ anObject
]

{ #category : 'lifecycle' }
PRCDebugSession >> abandon [
	"Drop this session without touching the execution process: a restarted
	 frame re-signaled and a fresh session supersedes this one."
	| wasLive |
	wasLive := lock critical: [
		state = #live
			ifTrue: [ state := #abandoned. true ]
			ifFalse: [ false ] ].
	wasLive ifTrue: [ self unregister ].
	^ wasLive
]

{ #category : 'accessing' }
PRCDebugSession >> capabilities [
	^ #( #inspect #proceed #terminate #stepOver #stepInto #stepThrough #restart #return )
]

{ #category : 'accessing' }
PRCDebugSession >> connection [
	^ connection
]

{ #category : 'accessing' }
PRCDebugSession >> contextAt: aFrameId [
	(aFrameId isInteger and: [ aFrameId > 0 ])
		ifFalse: [ PRCInvalidParametersError signal: 'Invalid debug frame identifier' ].
	^ frames at: aFrameId ifAbsent: [ PRCDebugTargetUnknown signal: 'Unknown or stale debug frame' ]
]

{ #category : 'accessing' }
PRCDebugSession >> contextsUpToBoundary [
	| current contexts |
	current := self topContext.
	contexts := OrderedCollection new.
	[ current notNil and: [ contexts size < self maxStackFrames ] ] whileTrue: [
		( current == boundary or: [ ( self isInternalFrame: current ) or: [ self isDispatchFrame: current ] ] )
			ifTrue: [ ^ contexts ].
		contexts add: current.
		current := current sender ].
	^ contexts
]

{ #category : 'accessing' }
PRCDebugSession >> exception [
	^ exception
]

{ #category : 'actions' }
PRCDebugSession >> finishWithValue: aValue [
	"Answer the pending request with aValue and end the session. The execution
	process is terminated: its handler will not send a failure reply."

	| shouldFinish |
	shouldFinish := lock critical: [
			                state = #live
				                ifTrue: [
						                state := #returned.
						                true ]
				                ifFalse: [ false ] ].
	shouldFinish ifFalse: [ PRCDebugSessionNotLive signal: 'Remote debug session is no longer live' ].
	[ requestId ifNotNil: [ connection send: (PRCResultMessage id: requestId value: aValue) ] ]
		on: Error
		do: [ :ignored | nil ].
	self unregister.
	[ process terminate ]
		on: Error
		do: [ :ignored | nil ].
	^ true
]

{ #category : 'accessing' }
PRCDebugSession >> frameDescriptorFor: aContext index: anIndex [
	| id frame homeId |
	id := frameIds at: aContext ifAbsent: [ PRCDebugTargetUnknown signal: 'Unknown debug frame' ].
	homeId := nil.
	aContext isBlockContext ifTrue: [
		| home |
		home := [ aContext activeHome ] on: Error do: [ :ignored | nil ].
		home ifNil: [ home := [ aContext home ] on: Error do: [ :ignored | nil ] ].
		home ifNotNil: [ homeId := frameIds at: home ifAbsent: [ nil ] ] ].
	frame := debugService frameFor: aContext index: anIndex.
	^ frame
		at: 'frameId' put: id;
		at: 'homeFrameId' put: homeId;
		at: 'protocol' put: ( self protocolNameOf: aContext );
		yourself
]

{ #category : 'accessing' }
PRCDebugSession >> frameValuesAt: aFrameId in: aConnection [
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
	( method notNil and: [ method isKindOf: CompiledBlock ] ) ifTrue: [ method := method method ].
	source := [ method sourceCode ] on: Error do: [ :ignored | nil ].
	values at: 'source' put: source.
	values at: 'protocol' put: (self protocolNameOf: context).
	^ values
]

{ #category : 'accessing' }
PRCDebugSession >> identifier [
	^ identifier
]

{ #category : 'accessing' }
PRCDebugSession >> indexOfContext: aContext [
	^ self contextsUpToBoundary detectIndex: [ :each | each == aContext ] ifNone: [ nil ]
]

{ #category : 'accessing' }
PRCDebugSession >> initializeOn: aConnection request: anIdentifier process: aProcess context: aContext exception: anException boundary: aBoundary [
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
	^ self
]

{ #category : 'accessing' }
PRCDebugSession >> isDispatchFrame: aContext [
	"Hide the perform dispatch that Object.invoke uses to reach the target;
	 it precedes the PRC service frames and is not user code."
	| selector sender |
	selector := [ aContext method selector ] on: Error do: [ :ignored | nil ].
	selector == #valueWithReceiver:arguments: ifFalse: [ ^ false ].
	sender := aContext sender.
	^ sender notNil and: [ self isInternalFrame: sender ]
]

{ #category : 'accessing' }
PRCDebugSession >> isInternalFrame: aContext [
	| method package |
	method := [ aContext method ] on: Error do: [ :ignored | nil ].
	method ifNil: [ ^ false ].
	package := [ method methodClass package name asString ] on: Error do: [ :ignored | '' ].
	^ #( 'PulsarRemoteRPC-Core' 'PulsarRemoteRPC-Server' 'PulsarRemoteRPC-Client' ) includes: package
]

{ #category : 'accessing' }
PRCDebugSession >> isLive [
	^ state = #live
]

{ #category : 'Protocol (accessing) - 32 selector(s)' }
PRCDebugSession >> maxStackFrames [
	^ PRCDebugService maxStackFrames
]

{ #category : 'accessing' }
PRCDebugSession >> performStep: aBlock frame: aFrameId [
	^ lock critical: [
		| frameContext newContext |
		self requireLive.
		frameContext := self contextAt: aFrameId.
		newContext := aBlock value: frameContext.
		newContext ifNotNil: [ context := newContext ].
		self stackPageFrom: 1 count: PRCDebugService maxStackPageItems ]
]

{ #category : 'accessing' }
PRCDebugSession >> proceed [
	| shouldResume |
	shouldResume := lock critical: [
		state = #live
			ifTrue: [ state := #proceeded. true ]
			ifFalse: [ false ] ].
	shouldResume ifFalse: [ PRCDebugSessionNotLive signal: 'Remote debug session is no longer live' ].
	self unregister.
	process resume.
	^ true
]

{ #category : 'accessing' }
PRCDebugSession >> process [
	^ process
]

{ #category : 'accessing' }
PRCDebugSession >> protocolNameOf: aContext [
	^ [ aContext method protocolName asString ] on: Error do: [ :ignored | nil ]
]

{ #category : 'accessing' }
PRCDebugSession >> rebuildFrameMaps: aCollection [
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
PRCDebugSession >> requestId [
	^ requestId
]

{ #category : 'accessing' }
PRCDebugSession >> requireLive [
	state = #live ifFalse: [ PRCDebugSessionNotLive signal: 'Remote debug session is no longer live' ]
]

{ #category : 'stepping' }
PRCDebugSession >> restartFrame: aFrameId [
	"Unwind to the selected context, replace its method with the current peer
	 compiled method and reset it to the initial bytecode. Mark the request as
	 restarted so a normal return answers success instead of the original
	 failure."
	^ self performStep: [ :frame |
		| method behavior current |
		method := [ frame method ] on: Error do: [ :ignored | nil ].
		( method notNil and: [ method isKindOf: CompiledBlock ] ) ifTrue: [ method := method method ].
		behavior := method ifNil: [ nil ] ifNotNil: [ :m | m methodClass ].
		process popTo: frame.
		process suspendedContext: frame.
		( method notNil and: [ behavior notNil ] )
			ifTrue: [
				current := [ behavior compiledMethodAt: method selector ] on: Error do: [ :ignored | method ].
				( current notNil and: [ frame isBlockContext not ] )
					ifTrue: [ process restartTopWith: current ]
					ifFalse: [ process restartTop ] ]
			ifFalse: [ process restartTop ].
		connection markRequestRestarted: requestId.
		frame ] frame: aFrameId
]

{ #category : 'stepping' }
PRCDebugSession >> returnExpression: aString frame: aFrameId [
	"Evaluate the expression in the selected remote frame and answer the
	 pending request with that value. This is a forced return: the execution
	 process is terminated and the client call completes with the value."
	| value |
	value := lock critical: [
		| frameContext |
		self requireLive.
		(aString isString and: [ aString isEmpty not ])
			ifFalse: [ PRCInvalidParametersError signal: 'Expected a return value expression' ].
		frameContext := self contextAt: aFrameId.
		OpalEvaluator new
			context: frameContext;
			evaluate: aString ].
	self finishWithValue: value.
	^ true
]

{ #category : 'accessing' }
PRCDebugSession >> session [
	^ session
]

{ #category : 'accessing' }
PRCDebugSession >> shutdown [
	| wasLive |
	wasLive := lock critical: [
		state = #live
			ifTrue: [ state := #terminated. true ]
			ifFalse: [ false ] ].
	wasLive ifTrue: [ [ process terminate ] on: Error do: [ :ignored | nil ] ].
	^ wasLive
]

{ #category : 'accessing' }
PRCDebugSession >> stackPageFrom: start count: count [
	| contexts page index |
	self requireLive.
	(start isInteger and: [ start >= 1 ])
		ifFalse: [ PRCInvalidParametersError signal: 'Invalid debug stack start' ].
	(count isInteger and: [ count > 0 ])
		ifFalse: [ PRCInvalidParametersError signal: 'Invalid debug stack count' ].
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
PRCDebugSession >> startedParameters [
	| method failureClass failureSelector message |
	method := [ context method ] on: Error do: [ :ignored | nil ].
	failureClass := [ method methodClass instanceSide name asString ] on: Error do: [ :ignored | '' ].
	failureSelector := [ method selector asString ] on: Error do: [ :ignored | '' ].
	( exception isKindOf: MessageNotUnderstood ) ifTrue: [
		message := [ exception message ] on: Error do: [ :ignored | nil ].
		message ifNotNil: [
			failureClass := [ message lookupClass printString ] on: Error do: [ :ignored | failureClass ].
			failureSelector := [ message selector asString ] on: Error do: [ :ignored | failureSelector ] ] ].
	^ Dictionary newFrom: {
		'sessionId' -> identifier.
		'requestId' -> requestId.
		'class' -> ( [ method methodClass instanceSide name asString ] on: Error do: [ :ignored | '' ] ).
		'selector' -> ( [ method selector asString ] on: Error do: [ :ignored | '' ] ).
		'failureClass' -> failureClass.
		'failureSelector' -> failureSelector.
		'message' -> ( [ exception messageText asString ] on: Error do: [ :ignored | exception class name asString ] ).
		'capabilities' -> self capabilities }
]

{ #category : 'accessing' }
PRCDebugSession >> stepInto: aFrameId [
	"Enter the selected message, matching the local debugger quick-method handling."
	^ self performStep: [ :frame |
		frame stepIntoQuickMethod: true.
		[ process step: frame ] ensure: [ frame stepIntoQuickMethod: false ].
		process suspendedContext ] frame: aFrameId
]

{ #category : 'accessing' }
PRCDebugSession >> stepOver: aFrameId [
	"Complete the selected message and stop after the invoked method returns."
	^ self performStep: [ :frame |
		frame stepIntoQuickMethod: false.
		process completeStep: frame ] frame: aFrameId
]

{ #category : 'accessing' }
PRCDebugSession >> stepThrough: aFrameId [
	"Run to the home context of the selected block, as the local debugger does."
	^ self performStep: [ :frame |
		frame stepIntoQuickMethod: false.
		process stepToHome: frame ] frame: aFrameId
]

{ #category : 'accessing' }
PRCDebugSession >> terminate [
	| request |
	request := lock critical: [
		state = #live
			ifTrue: [ state := #terminated. requestId ]
			ifFalse: [ nil ] ].
	request ifNil: [ ^ false ].
	self unregister.
	[ process terminate ] on: Error do: [ :ignored | nil ].
	[ request ifNotNil: [
		connection
			sendError: 'Remote debug session terminated'
			code: 'DebugTerminated'
			request: request ] ] on: Error do: [ :ignored | nil ].
	^ true
]

{ #category : 'accessing' }
PRCDebugSession >> topContext [
	^ context
]

{ #category : 'accessing' }
PRCDebugSession >> unregister [
	connection ifNotNil: [ connection removeDebugSession: self ]
]
