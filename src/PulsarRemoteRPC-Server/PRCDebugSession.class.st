"
PRCDebugSession is the server-side handle for a debuggable RPC request whose execution was interrupted by an error and kept suspended for remote inspection. It exists so a peer can examine and manipulate the real failing stack while the original request remains pending, instead of losing that stack when the error unwinds.

A session owns the suspended process and moves through a small set of states: it is live while operations are accepted, and ends by proceeding, terminating, returning a value, being abandoned when a restart re-signals into a fresh session, or being shut down with its connection. State changes are serialized, and an ended session unregisters from its connection. While live, the session offers bounded stack and frame inspection, stepping, frame restart, forced return, proceed and terminate. Frame identifiers are session-local handles rather than raw stack positions, and internal PulsarRemoteRPC frames plus the dispatch frame are hidden above the request boundary.

PRCConnection creates, registers and removes sessions and sends their start notification; the session uses the connection to send any result or termination reply for the pending request. PRCDebugSessionService exposes the session operations on the RPC dispatcher, while PRCDebugService provides frame descriptors, variable inspection and stack limits.

A live session handle supports calls such as:

```smalltalk
session stackPageFrom: 1 count: 20.
session stepOver: 1.
session proceed.
```

See PRCConnection>>startDebugSessionFor:request:boundary:, PRCDebugSessionService>>installOn: and PRCDebugSessionTest.
"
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
	[ requestId ifNotNil: [ connection send: (PRCResultMessage id: requestId value: (PRCObjectService resultFor: aValue in: connection)) ] ]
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
PRCDebugSession >> frameValuesAt: frameIdentifier in: aConnection [
	| context index values method source |

	context := self contextAt: frameIdentifier.
	index := self indexOfContext: context.
	values := debugService
		valuesFor: context
		index: (index ifNil: [ 1 ])
		identifier: frameIdentifier printString
		in: aConnection.
	values removeKey: 'stopId' ifAbsent: [ nil ].
	values at: 'frameId' put: frameIdentifier.
	method := [ context method ] on: Error do: [ :e | nil ].
	(method notNil and: [ method isKindOf: CompiledBlock ])
		ifTrue: [ method := method method ].
	source := [ method sourceCode ] on: Error do: [ :e | nil ].
	values at: 'method' put: (method ifNotNil: [
		aConnection export: method ]).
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

{ #category : 'private - process control' }
PRCDebugSession >> prcActivateReturn: aContext value: value on: currentContext [
	"Activate a return from aContext in place of currentContext."

	^ currentContext
		activateMethod: Context theReturnMethod
		withArgs: { value }
		receiver: aContext
		class: aContext class
]

{ #category : 'private - process control' }
PRCDebugSession >> prcComplete: aContext [
	"Run the debuggee until aContext returns. Signal any unhandled unwind error."

	| current pair error |
	current := process suspendedContext.
	process suspendedContext: nil.
	pair := Processor activeProcess
		evaluate: [ current runUntilErrorOrReturnFrom: aContext ]
		onBehalfOf: process.
	process suspendedContext: (pair first ifNil: [ current ]).
	error := pair second.
	error ifNotNil: [ error signal ].
	^ process suspendedContext
]

{ #category : 'private - process control' }
PRCDebugSession >> prcCompleteStep: aContext [
	"Step over aContext in the debuggee."

	| callee |
	process suspendedContext == aContext ifFalse: [
		^ self prcComplete: (process calleeOf: aContext) ].
	callee := self prcStep: aContext.
	callee == aContext ifTrue: [ ^ callee ].
	aContext isDead ifTrue: [ ^ process suspendedContext ].
	^ self prcComplete: callee
]

{ #category : 'private - process control' }
PRCDebugSession >> prcPopTo: aContext [
	"Unwind the debuggee to aContext, running unwind blocks. Answer the new top context."

	| callee |
	process == Processor activeProcess
		ifTrue: [ self error: 'The active process cannot pop contexts' ].
	callee := process calleeOf: aContext.
	callee ifNil: [ ^ aContext ].
	^ Processor activeProcess
		evaluate: [ self prcReturn: callee value: callee receiver ]
		onBehalfOf: process
]

{ #category : 'private - process control' }
PRCDebugSession >> prcRefreshFrame: aContext with: aCompiledMethod [
	"Reset aContext to its initial bytecode, using aCompiledMethod for method frames."

	( aCompiledMethod notNil and: [ aContext isBlockContext not ] )
		ifTrue: [ aContext privRefreshWith: aCompiledMethod ]
		ifFalse: [ aContext privRefresh ]
]

{ #category : 'private - process control' }
PRCDebugSession >> prcReturn: aContext value: value [
	"Return from aContext with value, running unwind blocks on the way."

	| current |
	current := process suspendedContext.
	current == aContext ifTrue: [
		Processor activeProcess
			evaluate: [ process suspendedContext: (aContext return: value from: aContext) ]
			onBehalfOf: process.
		^ process suspendedContext ].
	Processor activeProcess
		evaluate: [ process suspendedContext: (self prcActivateReturn: aContext value: value on: current) ]
		onBehalfOf: process.
	^ self prcComplete: aContext
]

{ #category : 'private - process control' }
PRCDebugSession >> prcStep: aContext [
	"Step the debuggee from aContext."

	^ Processor activeProcess
		evaluate: [
			process suspendedContext == aContext
				ifTrue: [ process suspendedContext: process suspendedContext step ]
				ifFalse: [ self prcComplete: (process calleeOf: aContext) ] ]
		onBehalfOf: process
]

{ #category : 'private - process control' }
PRCDebugSession >> prcStepContext: aContext toHome: selectedContext [
	"Step aContext until its home is selectedContext. Answer the new top and any error."

	| here error wrapperContext home current |
	here := thisContext.
	error := nil.
	wrapperContext := selectedContext insertSender: (Context
		contextOn: Exception do: [ :ex |
			error
				ifNil: [ error := ex. ex resumeUnchecked: here jump ]
				ifNotNil: [ ex pass ] ]).
	home := selectedContext home.
	current := aContext step.
	home == current home ifTrue: [
		selectedContext terminateTo: wrapperContext sender.
		^ { current. error } ].
	[ current := current step.
	  error ifNotNil: [
		  selectedContext terminateTo: wrapperContext sender.
		  ^ { current. error } ].
	  home == current home ] whileFalse: [
		( home isDead or: [ current willFailReturn ] ) ifTrue: [
			^ { current. nil } ] ].
	selectedContext terminateTo: wrapperContext sender.
	^ { current. nil }
]

{ #category : 'private - process control' }
PRCDebugSession >> prcStepToHome: aContext [
	"Step the debuggee until the home of the top context is aContext."

	| current pair error |
	current := process suspendedContext.
	process suspendedContext: nil.
	pair := Processor activeProcess
		evaluate: [ self prcStepContext: current toHome: aContext ]
		onBehalfOf: process.
	process suspendedContext: pair first.
	error := pair second.
	error ifNotNil: [
		process suspendedContext: error signalerContext.
		process suspendedContext push: nil ].
	^ process suspendedContext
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
		| method behavior current newTop |
		method := [ frame method ] on: Error do: [ :ignored | nil ].
		( method notNil and: [ method isKindOf: CompiledBlock ] )
			ifTrue: [ method := method method ].
		behavior := method ifNil: [ nil ] ifNotNil: [ :m | m methodClass ].
		newTop := self prcPopTo: frame.
		newTop == frame ifFalse: [
			PRCDebugError signal: 'The selected frame could not be reached while unwinding' ].
		process suspendedContext: frame.
		current := method ifNil: [ nil ] ifNotNil: [ :m |
			[ behavior compiledMethodAt: m selector ] on: Error do: [ :ignored | m ] ].
		self prcRefreshFrame: frame with: current.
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
		frame compiledCode stepIntoQuickMethods: true.
		[ self prcStep: frame ] ensure: [ frame compiledCode stepIntoQuickMethods: false ].
		process suspendedContext ] frame: aFrameId
]

{ #category : 'accessing' }
PRCDebugSession >> stepOver: aFrameId [
	"Complete the selected message and stop after the invoked method returns."

	^ self performStep: [ :frame |
		frame compiledCode stepIntoQuickMethods: false.
		self prcCompleteStep: frame ] frame: aFrameId
]

{ #category : 'accessing' }
PRCDebugSession >> stepThrough: aFrameId [
	"Run to the home context of the selected block, as the local debugger does."

	^ self performStep: [ :frame |
		frame compiledCode stepIntoQuickMethods: false.
		self prcStepToHome: frame ] frame: aFrameId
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
