Class {
	#name : 'PRCDebugSessionTest',
	#superclass : 'TestCase',
	#instVars : [
		'server',
		'client',
		'clientDispatcher',
		'sessionSemaphore',
		'startedSession',
		'callSemaphore',
		'callResult'
	],
	#category : 'PulsarRemoteRPC-Tests',
	#package : 'PulsarRemoteRPC-Tests'
}

{ #category : 'private' }
PRCDebugSessionTest >> assertUncaughtCommandCancellation: operationBlock [
	| code handler caller session source successes failures |

	session := nil.
	client autoDebugFailures: true.
	source := 'Object allClassesAndTraits'.
	code := SpCodePresenter new.
	code beForObject: (client environment at: #Object).
	code environment: client environment.
	code text: source.
	code selectAll.
	successes := OrderedCollection new.
	failures := OrderedCollection new.
	code announcer
		when: SpCodeEvaluationSucceedAnnouncement
		do: [ :each | successes add: each ]
		for: self.
	code announcer
		when: SpCodeEvaluationFailedAnnouncement
		do: [ :each | failures add: each ]
		for: self.
	handler := PRCDisconnectionErrorHandlerFixture new.
	caller := [
		Processor activeProcess errorHandler: handler.
		[ operationBlock value: code ] ensure: [ callSemaphore signal ]
	] forkAt: Processor userBackgroundPriority.
	[
		session := self waitForSession.
		session terminate.
		self deny: (callSemaphore waitTimeoutMilliseconds: 5000).
		self assert: handler submitted isEmpty.
		self assert: handler logged isEmpty.
		self assert: successes isEmpty.
		self assert: failures size equals: 1.
		self assert: (failures first error isKindOf: PRCRemoteDebugTerminated).
		self assert: code text asString equals: source.
		self assert: code selectedText asString equals: source.
		self assert: client isRunning.
		self assert: client pendingCount equals: 0.
		self assert: client remoteDebugSessions isEmpty
	] ensure: [
		session ifNotNil: [ session terminate ].
		client close.
		caller isTerminated ifFalse: [ caller terminate ].
		code announcer unsubscribe: self ]
]

{ #category : 'running' }
PRCDebugSessionTest >> setUp [
	super setUp.
	server := PRCServer new.
	server dispatcher register: 'debugBoom' do: [ :ignored | 1 / 0 ].
	server dispatcher register: 'editBoom' do: [ :ignored | PRCEditFixture new value ].
	server dispatcher register: 'editBlockBoom' do: [ :ignored | PRCEditFixture new valueBlock ].
	server dispatcher register: 'editClassBoom' do: [ :ignored | PRCEditFixture answer ].
	server dispatcher register: 'echo' do: [ :value | value ].
	server startOnPort: 0.
	clientDispatcher := PRCDispatcher new.
	client := PRCConnection connectTo: '127.0.0.1' port: server port dispatcher: clientDispatcher.
	client autoDebugFailures: false.
	client prefetchEnabled: false.
	sessionSemaphore := Semaphore new.
	startedSession := nil.
	callSemaphore := Semaphore new.
	callResult := Array new: 2.
	client onDebugStarted: [ :session |
		startedSession := session.
		sessionSemaphore signal ]
]

{ #category : 'running' }
PRCDebugSessionTest >> startAutoDebugCall [
	[
		[ callResult at: 1 put: ( client call: 'Object.invoke'
			with: ( Dictionary newFrom: {
				'receiver' -> ( client environment at: #Object ).
				'selector' -> 'doesNotExist'.
				'arguments' -> #() } )
			timeoutMilliseconds: 30000 ) ]
			on: Error do: [ :error | callResult at: 2 put: error ].
		callSemaphore signal ] forkAt: Processor userBackgroundPriority
]

{ #category : 'tests' }
PRCDebugSessionTest >> startDebugCall [
	[
		[ callResult at: 1 put: ( client call: 'debugBoom' with: nil debug: true ) ]
			on: Error do: [ :error | callResult at: 2 put: error ].
		callSemaphore signal ] forkAt: Processor userBackgroundPriority
]

{ #category : 'running' }
PRCDebugSessionTest >> startEditDebugCall [
	[
		[ callResult at: 1 put: ( client call: 'editBoom' with: nil timeoutMilliseconds: 30000 debug: true ) ]
			on: Error do: [ :error | callResult at: 2 put: error ].
		callSemaphore signal ] forkAt: Processor userBackgroundPriority
]

{ #category : 'running' }
PRCDebugSessionTest >> startEditDebugCallFor: aMethodName [
	[
		[ callResult at: 1 put: ( client call: aMethodName with: nil timeoutMilliseconds: 30000 debug: true ) ]
			on: Error do: [ :error | callResult at: 2 put: error ].
		callSemaphore signal ] forkAt: Processor userBackgroundPriority
]

{ #category : 'running' }
PRCDebugSessionTest >> startEvaluationCallFor: sourceString [

	[
		[
			| compiler |

			compiler := (SpCodeObjectInteractionModel on:
				(client environment at: #Object)) compiler.
			callResult at: 1 put: (compiler source: sourceString; evaluate)
		] on: Error do: [ :e | callResult at: 2 put: e ].
		callSemaphore signal
	] forkAt: Processor userBackgroundPriority
]

{ #category : 'tests' }
PRCDebugSessionTest >> tearDown [
	[ startedSession ifNotNil: [ :each | each isLive ifTrue: [ each terminate ] ] ]
		on: Error do: [ :ignored | nil ].
	client ifNotNil: [ [ client close ] on: Error do: [ :ignored | nil ] ].
	server ifNotNil: [ [ server stop ] on: Error do: [ :ignored | nil ] ].
	super tearDown
]

{ #category : 'tests' }
PRCDebugSessionTest >> testAutoDebugEvaluationKeepsCompilationErrorsOnTheFailBlock [

	client autoDebugFailures: true.
	[
		[
			| compiler |

			compiler := (SpCodeObjectInteractionModel on:
				(client environment at: #Object)) compiler.
			compiler failBlock: [ :error | #compilationHandled ].
			callResult at: 1 put: (compiler source: 'self 1 +'; evaluate)
		] on: Error do: [ :e | callResult at: 2 put: e ].
		callSemaphore signal
	] forkAt: Processor userBackgroundPriority.
	self deny: (callSemaphore waitTimeoutMilliseconds: 5000).
	self assert: (callResult at: 2) isNil.
	self assert: (callResult at: 1) equals: #compilationHandled.
	self assert: startedSession isNil.
	self assert: client remoteDebugSessions isEmpty
]

{ #category : 'tests' }
PRCDebugSessionTest >> testAutoDebugEvaluationPreservesOtherRuntimeErrors [
	| session |

	client autoDebugFailures: true.
	self startEvaluationCallFor: '1 / 0'.
	session := self waitForSession.
	self assert: session isLive.
	self deny: session isInterruptedContextDoesNotUnderstand.
	self assert: session frames first selector asString equals: '/'.
	self assert: session frames first receiver equals: 1.
	session terminate.
	self deny: (callSemaphore waitTimeoutMilliseconds: 5000).
	self assert: (callResult at: 2) code equals: 'DebugTerminated'
]

{ #category : 'tests' }
PRCDebugSessionTest >> testAutoDebugEvaluationPreservesTheRemoteDNU [
	| session frames |

	client autoDebugFailures: true.
	self startEvaluationCallFor: 'Object allClassesAndTraits size'.
	session := self waitForSession.
	self assert: session isLive.
	self assert: session isInterruptedContextDoesNotUnderstand.
	self assert: (session exception messageText includesSubstring: 'allClassesAndTraits').
	frames := session frames.
	self assert: (frames anySatisfy: [ :each |
		each selector asString = 'handleDoesNotUnderstand:to:' ]).
	self assert: (frames anySatisfy: [ :each |
		each selector asString = 'doesNotUnderstand:' ]).
	self assert: (frames anySatisfy: [ :each |
		each selector asString = 'DoIt' ]).
	self deny: (frames anySatisfy: [ :each |
		each className = 'PRCPendingCall' ]).
	self assert: (callSemaphore waitTimeoutMilliseconds: 100).
	session terminate.
	self deny: (callSemaphore waitTimeoutMilliseconds: 5000).
	self assert: (callResult at: 2) code equals: 'DebugTerminated'.
	self deny: session isLive.
	self assert: client remoteDebugSessions isEmpty.
	server sessions do: [ :each | self assert: each debugSessions isEmpty ]
]

{ #category : 'tests' }
PRCDebugSessionTest >> testAutoDebugEvaluationReturnsSuccessfulResults [

	client autoDebugFailures: true.
	self startEvaluationCallFor: 'self environment size'.
	self deny: (callSemaphore waitTimeoutMilliseconds: 5000).
	self assert: (callResult at: 2) isNil.
	self assert: (callResult at: 1) equals: Object environment size.
	self assert: startedSession isNil.
	self assert: client remoteDebugSessions isEmpty
]

{ #category : 'tests' }
PRCDebugSessionTest >> testAutoDebugKeepsTheCallWaitingForTheSession [
	| session |
	client autoDebugFailures: true.
	self startAutoDebugCall.
	session := self waitForSession.
	self assert: session isLive.
	"A synchronously debugged call keeps waiting instead of continuing with nil."
	self assert: ( callSemaphore waitTimeoutMilliseconds: 300 ).
	session terminate.
	self deny: ( callSemaphore waitTimeoutMilliseconds: 5000 ).
	self assert: ( callResult at: 1 ) isNil.
	self assert: ( callResult at: 2 ) code equals: 'DebugTerminated'
]

{ #category : 'tests' }
PRCDebugSessionTest >> testAutoDebugSelection [

	client autoDebugFailures: false.
	self deny: (client shouldAutoDebugMethod: 'Object.invoke' lane: 'interactive').
	self deny: (client shouldAutoDebugMethod: 'Evaluator.evaluate' lane: 'interactive').
	client autoDebugFailures: true.
	self assert: (client shouldAutoDebugMethod: 'Object.invoke' lane: 'interactive').
	self assert: (client shouldAutoDebugMethod: 'Block.invoke' lane: 'interactive').
	self assert: (client shouldAutoDebugMethod: 'Evaluator.evaluate' lane: 'interactive').
	self deny: (client shouldAutoDebugMethod: 'Object.invoke' lane: 'bulk').
	self deny: (client shouldAutoDebugMethod: 'Evaluator.evaluate' lane: 'bulk').
	self deny: (client shouldAutoDebugMethod: 'Debug.sessionStack' lane: 'interactive').
	self deny: (client shouldAutoDebugMethod: 'echo' lane: 'interactive')
]

{ #category : 'tests' }
PRCDebugSessionTest >> testBlockDoItFrameProvidesItsEnclosingMethod [
	| session frame method |

	client autoDebugFailures: true.
	self startEvaluationCallFor: '[ Object allClassesAndTraits ] value'.
	session := self waitForSession.
	frame := session frames detect: [ :each |
		each isBlockContext and: [ each selector = 'DoIt' ] ].
	self assert: (frame frameValues at: 'method' ifAbsent: [ nil ]) notNil.
	method := frame method.
	self assert: method notNil.
	self assert: method selector equals: #DoIt.
	self assert: (method sourceCode includesSubstring: '[ Object allClassesAndTraits ] value').
	self assert: method ast notNil.
	self assert: frame sourceStart isInteger.
	self assert: frame sourceEnd isInteger.
	self assert: startedSession identicalTo: session.
	self assert: (sessionSemaphore waitTimeoutMilliseconds: 50).
	session terminate.
	self deny: (callSemaphore waitTimeoutMilliseconds: 5000)
]

{ #category : 'tests' }
PRCDebugSessionTest >> testClosingTheConnectionEndsTheEvaluatedDNU [
	| session |

	client autoDebugFailures: true.
	self startEvaluationCallFor: 'Object allClassesAndTraits size'.
	session := self waitForSession.
	self assert: session isInterruptedContextDoesNotUnderstand.
	client close.
	self deny: (callSemaphore waitTimeoutMilliseconds: 5000).
	self deny: session isLive.
	self assert: client remoteDebugSessions isEmpty.
	(Delay forMilliseconds: 300) wait.
	server sessions do: [ :each | self assert: each debugSessions isEmpty ]
]

{ #category : 'tests' }
PRCDebugSessionTest >> testClosingTheConnectionEndsTheLiveSession [
	| session |
	self startDebugCall.
	session := self waitForSession.
	client close.
	self deny: ( callSemaphore waitTimeoutMilliseconds: 5000 ).
	self deny: session isLive.
	self assert: session frames isEmpty.
	self assert: client remoteDebugSessions isEmpty.
	( Delay forMilliseconds: 300 ) wait.
	server sessions do: [ :each | self assert: each debugSessions isEmpty ]
]

{ #category : 'tests' }
PRCDebugSessionTest >> testDebugCallIgnoresTheTimeout [
	| session |
	[ [ callResult at: 1 put: ( client call: 'debugBoom' with: nil timeoutMilliseconds: 100 debug: true ) ]
			on: Error do: [ :error | callResult at: 2 put: error ].
		callSemaphore signal ] forkAt: Processor userBackgroundPriority.
	session := self waitForSession.
	( Delay forMilliseconds: 500 ) wait.
	self assert: ( callResult at: 2 ) isNil.
	session terminate.
	self deny: ( callSemaphore waitTimeoutMilliseconds: 5000 ).
	self assert: ( callResult at: 2 ) code equals: 'DebugTerminated'
]

{ #category : 'tests' }
PRCDebugSessionTest >> testDebugSessionLeavesWorkersAvailable [
	| session |
	self startDebugCall.
	session := self waitForSession.
	self assert: ( client call: 'echo' with: 42 timeoutMilliseconds: 3000 ) equals: 42.
	session terminate.
	self deny: ( callSemaphore waitTimeoutMilliseconds: 5000 )
]

{ #category : 'tests' }
PRCDebugSessionTest >> testDebugTerminationCodeWithFailureLocatorIsNotSuppressed [
	| session failure handler |

	server dispatcher register: 'terminationLookalike' do: [ :ignored |
		(PRCRemoteError
			code: 'DebugTerminated'
			message: 'A genuine peer failure with a locator'
			failureId: 'peer-failure'
			owner: nil
			connection: nil) signal ].
	[
		[
			client call: 'terminationLookalike' with: nil debug: true
		] on: Error do: [ :e | callResult at: 2 put: e ].
		callSemaphore signal
	] forkAt: Processor userBackgroundPriority.
	session := self waitForSession.
	session proceed.
	self deny: (callSemaphore waitTimeoutMilliseconds: 5000).
	failure := callResult at: 2.
	self assert: failure code equals: 'DebugTerminated'.
	self assert: failure failureId equals: 'peer-failure'.
	handler := PRCDisconnectionErrorHandlerFixture new.
	handler handleError: failure log: false.
	self assert: handler submitted asArray equals: { failure }
]

{ #category : 'tests' }
PRCDebugSessionTest >> testDefaultExceptionHasNoRemoteSession [
	self assert: ( Error new remoteDebugSession ) isNil.
	self assert: ( ( PRCRemoteError code: 'HandlerError' message: 'x' failureId: nil owner: nil connection: nil ) remoteDebugSession ) isNil
]

{ #category : 'tests' }
PRCDebugSessionTest >> testDoItFrameProvidesTheExecutingMethod [
	| session frame model contextModel method interaction invocations |

	client autoDebugFailures: true.
	self startEvaluationCallFor: 'Object allClassesAndTraits'.
	session := self waitForSession.
	frame := session frames detect: [ :each | each selector = 'DoIt' ].
	self assert: (frame frameValues at: 'method' ifAbsent: [ nil ]) notNil.
	invocations := OrderedCollection new.
	server dispatcher register: 'Object.invoke' withSessionDo: [ :parameters :connection |
		invocations add: (parameters at: 'selector').
		PRCObjectService invoke: parameters in: connection ].
	model := PRCRemoteDebuggerModel newEnvironment: PvEnvironmentModel onSystem entity: session.
	contextModel := model stack detect: [ :each | each context frameId = frame frameId ].
	method := contextModel method.
	self assert: method notNil.
	self assert: (PRCRemoteObject localClassOf: method) equals: PRCRemoteMethod.
	self assert: method context identicalTo: contextModel context.
	self assert: method selector equals: #DoIt.
	self assert: method sourceCode equals: contextModel sourceCode.
	self assert: (method sourceCode includesSubstring: 'Object allClassesAndTraits').
	self assert: method ast notNil.
	self deny: (PRCRemoteObject isProxy: method ast).
	interaction := contextModel newMethodInteractionModel.
	self assert: interaction notNil.
	self assert: interaction behavior identicalTo: contextModel methodClass.
	self assert: method pragmas notNil.
	self deny: (invocations includes: 'compiledMethodAt:').
	self assert: startedSession identicalTo: session.
	self assert: (sessionSemaphore waitTimeoutMilliseconds: 50).
	session terminate.
	self deny: (callSemaphore waitTimeoutMilliseconds: 5000)
]

{ #category : 'tests' }
PRCDebugSessionTest >> testDoesNotUnderstandDetection [
	| session |
	session := PRCRemoteDebugSession on: ( Dictionary newFrom: {
		'sessionId' -> 'probe'. 'requestId' -> 1. 'class' -> 'Symbol'.
		'selector' -> 'handleDoesNotUnderstand:to:'.
		'failureClass' -> 'Object class'. 'failureSelector' -> 'doesNotExist'.
		'message' -> 'Message not understood: Object class >> #doesNotExist (MessageNotUnderstood)'.
		'capabilities' -> #() } ) connection: nil.
	self assert: session isInterruptedContextDoesNotUnderstand.
	self assert: session name equals: 'Remote: Object class>>doesNotExist'
]

{ #category : 'tests' }
PRCDebugSessionTest >> testEditCompilesAndRestartsABlockFrame [
	| session blockFrame protocol |
	protocol := ( PRCEditFixture protocolOfSelector: #value ) name.
	[ PRCEditFixture compile: 'valueBlock
	^ [ 1 / 0 ] value' classified: protocol.
	  self startEditDebugCallFor: 'editBlockBoom'.
	  session := self waitForSession.
	  blockFrame := session frames detect: [ :each | each isBlockContext ].
	  self assert: blockFrame activeHome notNil.
	  self assert: ( session recompileMethodTo: 'valueBlock ^ 42' inContext: blockFrame notifying: nil force: false ).
	  session restart: blockFrame.
	  session proceed.
	  self deny: ( callSemaphore waitTimeoutMilliseconds: 5000 ).
	  self assert: ( callResult at: 1 ) equals: 42 ]
		ensure: [ [ PRCEditFixture removeSelector: #valueBlock ] on: Error do: [ :e | nil ] ]
]

{ #category : 'tests' }
PRCDebugSessionTest >> testEditCompilesAndRestartsAClassSideMethod [
	| session frame original protocol |
	original := ( PRCEditFixture class >> #answer ) sourceCode.
	protocol := ( PRCEditFixture class protocolOfSelector: #answer ) name.
	[ PRCEditFixture class compile: 'answer
	^ 1 / 0' classified: protocol.
	  self startEditDebugCallFor: 'editClassBoom'.
	  session := self waitForSession.
	  frame := session frames detect: [ :each | each selector = 'answer' ].
	  self assert: frame side equals: 'class'.
	  self assert: ( session recompileMethodTo: 'answer ^ 42' inContext: frame notifying: nil force: false ).
	  session restart: frame.
	  session proceed.
	  self deny: ( callSemaphore waitTimeoutMilliseconds: 5000 ).
	  self assert: ( callResult at: 1 ) equals: 42 ]
		ensure: [ PRCEditFixture class compile: original classified: protocol ]
]

{ #category : 'tests' }
PRCDebugSessionTest >> testEditCompilesAndRestartsANonTopFrame [
	| session frame original protocol |
	original := ( PRCEditFixture >> #value ) sourceCode.
	protocol := ( PRCEditFixture protocolOfSelector: #value ) name.
	[ PRCEditFixture compile: 'value ^ self outerValue' classified: protocol.
	  PRCEditFixture compile: 'outerValue ^ [ self innerValue ] ensure: [ Smalltalk at: #PRCUnwindProbe put: true ]' classified: protocol.
	  PRCEditFixture compile: 'innerValue ^ 1 / 0' classified: protocol.
	  Smalltalk at: #PRCUnwindProbe put: false.
	  self startEditDebugCall.
	  session := self waitForSession.
	  frame := session frames detect: [ :each | each selector = 'value' ].
	  self assert: frame notNil.
	  self deny: session frames first selector = 'value'.
	  self assert: ( session recompileMethodTo: 'value ^ 42' inContext: frame notifying: nil force: false ).
	  session restart: frame.
	  self assert: ( Smalltalk at: #PRCUnwindProbe ifAbsent: [ false ] ).
	  session proceed.
	  self deny: ( callSemaphore waitTimeoutMilliseconds: 5000 ).
	  self assert: ( callResult at: 1 ) equals: 42 ]
		ensure: [
			PRCEditFixture compile: original classified: protocol.
			#( #outerValue #innerValue ) do: [ :selector |
				[ PRCEditFixture removeSelector: selector ] on: Error do: [ :ignored | nil ] ].
			Smalltalk globals removeKey: #PRCUnwindProbe ifAbsent: [ nil ] ]
]

{ #category : 'tests' }
PRCDebugSessionTest >> testEditCompilesAndRestartsTheRemoteMethod [
	| session frame original protocol |
	original := ( PRCEditFixture >> #value ) sourceCode.
	protocol := ( PRCEditFixture protocolOfSelector: #value ) name.
	[ PRCEditFixture compile: 'value
	^ 1 / 0' classified: protocol.
	  self startEditDebugCall.
	  session := self waitForSession.
	  frame := session frames detect: [ :each | each selector = 'value' ].
	  self assert: ( session recompileMethodTo: 'value ^ 42' inContext: frame notifying: nil force: false ).
	  session restart: frame.
	  session proceed.
	  self deny: ( callSemaphore waitTimeoutMilliseconds: 5000 ).
	  self assert: ( callResult at: 1 ) equals: 42 ]
		ensure: [ PRCEditFixture compile: original classified: protocol ]
]

{ #category : 'tests' }
PRCDebugSessionTest >> testEditReportsCompileErrors [
	| session frame notifier original protocol |
	original := ( PRCEditFixture >> #value ) sourceCode.
	protocol := ( PRCEditFixture protocolOfSelector: #value ) name.
	[ PRCEditFixture compile: 'value
	^ 1 / 0' classified: protocol.
	  self startEditDebugCall.
	  session := self waitForSession.
	  frame := session frames detect: [ :each | each selector = 'value' ].
	  notifier := PRCDebugNotifierStub new.
	  self deny: ( session recompileMethodTo: 'value ^ (' inContext: frame notifying: notifier force: false ).
	  self assert: notifier message notNil.
	  self should: [ PRCEditFixture new value ] raise: ZeroDivide.
	  session terminate ]
		ensure: [ PRCEditFixture compile: original classified: protocol ]
]

{ #category : 'tests' }
PRCDebugSessionTest >> testErrorHandlerOpensTheRemoteSession [
	| stub error |
	stub := PRCDebugOpeningStub new.
	error := PRCRemoteError code: 'RemoteDebugging' message: 'remote' failureId: nil owner: nil connection: nil.
	error remoteSession: stub.
	[ error signal ] on: PRCRemoteError do: [ :e |
		PulsarErrorHandler new handleError: e log: false ].
	self assert: stub opened
]

{ #category : 'tests' }
PRCDebugSessionTest >> testLiveSessionStartsWithStackAndFrameValues [
	| session frames first |
	self startDebugCall.
	session := self waitForSession.
	self assert: session isLive.
	self assert: ( session capabilities includes: #stepOver ).
	self assert: ( session capabilities includes: #restart ).
	frames := session frames.
	self assert: frames notEmpty.
	first := frames first.
	self assert: first className equals: 'SmallInteger'.
	self assert: first selector asString equals: '/'.
	self assert: ( first temporaryVariableNames includes: 'aNumber' ).
	self assert: first sourceCode notNil.
	self assert: first receiver equals: 1
]

{ #category : 'tests' }
PRCDebugSessionTest >> testMalformedEvaluatorReplyStillSignalsAnError [
	| code resultReached failure |

	server dispatcher
		register: 'Evaluator.evaluate'
		withSessionDo: [ :parameters :connection | 42 ].
	code := SpCodePresenter new.
	code beForObject: (client environment at: #Object).
	code environment: client environment.
	resultReached := false.
	failure := [
		(SpCodeSelectionCommand forContext: code)
			evaluate: '1 + 2'
			andDo: [ :each | resultReached := true ]
	] on: Error do: [ :e | e ].
	self assert: failure class equals: Error.
	self assert: failure messageText equals: 'Invalid evaluator response'.
	self deny: (PulsarErrorHandler isExpectedDisconnection: failure).
	self deny: resultReached
]

{ #category : 'tests' }
PRCDebugSessionTest >> testNonDebugTerminationCodeIsNotSuppressed [
	| failure handler |

	server dispatcher register: 'terminationLookalike' do: [ :ignored |
		(PRCRemoteError code: 'DebugTerminated' message: 'A non-debug service error') signal ].
	failure := [
		client call: 'terminationLookalike' with: nil timeoutMilliseconds: 3000
	] on: PRCRemoteError do: [ :e | e ].
	self assert: failure code equals: 'DebugTerminated'.
	self assert: failure class equals: PRCRemoteError.
	handler := PRCDisconnectionErrorHandlerFixture new.
	handler handleError: failure log: false.
	self assert: handler submitted asArray equals: { failure }.
	self assert: client isRunning
]

{ #category : 'tests' }
PRCDebugSessionTest >> testOpenDebuggerOnDebugStartedEnablesAutoDebug [
	client openDebuggerOnDebugStarted.
	self assert: client autoDebugFailures
]

{ #category : 'tests' }
PRCDebugSessionTest >> testOupsSubmitOpensARemoteSession [
	| stub error request |
	stub := PRCDebugOpeningStub new.
	error := PRCRemoteError code: 'RemoteDebugging' message: 'remote' failureId: nil owner: nil connection: nil.
	error remoteSession: stub.
	request := OupsDebugRequest newForException: error.
	request submit.
	self assert: stub opened
]

{ #category : 'tests' }
PRCDebugSessionTest >> testProceedResumesTheHandlerAndFailsTheCall [
	| session error |
	self startDebugCall.
	session := self waitForSession.
	session proceed.
	self deny: ( callSemaphore waitTimeoutMilliseconds: 5000 ).
	self assert: ( callResult at: 1 ) isNil.
	error := callResult at: 2.
	self assert: ( error isKindOf: PRCRemoteError ).
	self assert: error code equals: 'HandlerError'
]

{ #category : 'tests' }
PRCDebugSessionTest >> testRemoteContextProvidesTheMethodFacade [
	| session model contextModel method interaction |
	self startDebugCall.
	session := self waitForSession.
	model := PRCRemoteDebuggerModel newEnvironment: PvEnvironmentModel onSystem entity: session.
	contextModel := model stack first.
	method := contextModel method.
	self assert: method notNil.
	self assert: ( PRCRemoteObject isProxy: method ).
	self assert: ( PRCRemoteObject localClassOf: method ) == PRCRemoteMethod.
	self assert: method selector asString equals: '/'.
	self assert: method sourceCode notNil.
	self assert: method ast notNil.
	self assert: method methodClass notNil.
	self assert: method revision notNil.
	self assert: method method == method.
	self assert: ( method inspectionContexts anySatisfy: [ :each | each title = 'Method Source' ] ).
	self assert: method protocol notNil.
	self assert: method pragmas notNil.
	self deny: method allInspectorNodes isEmpty.
	interaction := contextModel newMethodInteractionModel.
	self assert: interaction notNil.
	self assert: interaction behavior == contextModel methodClass.
	session terminate
]

{ #category : 'tests' }
PRCDebugSessionTest >> testRemoteSessionAnswersDebuggerProtocol [
	| session model contextModel stream |
	self startDebugCall.
	session := self waitForSession.
	model := PRCRemoteDebuggerModel newEnvironment: PvEnvironmentModel onSystem entity: session.
	contextModel := model stack first.
	self assert: session context == session interruptedContext.
	self assert: session exception notNil.
	self deny: ( session recompileMethodTo: '1' inContext: session context notifying: nil force: false ).
	self assert: contextModel canNotBeCompiledReason isNil.
	self assert: contextModel canBeCompiled.
	self deny: contextModel canExecuteCreateMissingMethodCommand.
	stream := WriteStream on: String new.
	session context printStackTraceOn: stream.
	self deny: stream contents isEmpty.
	session terminate
]

{ #category : 'tests' }
PRCDebugSessionTest >> testRemovedFrameKeepsTheExecutingMethod [
	| protocol session frame method |

	self deny: (PRCEditFixture includesSelector: #suspendedFrameFixture).
	protocol := (PRCEditFixture methodDictionary at: #value) protocolName.
	[
		PRCEditFixture compile: 'suspendedFrameFixture ^ 1 / 0' classified: protocol.
		client autoDebugFailures: true.
		self startEvaluationCallFor: 'PRCEditFixture new suspendedFrameFixture'.
		session := self waitForSession.
		PRCEditFixture removeSelector: #suspendedFrameFixture.
		frame := session frames detect: [ :each | each selector = 'suspendedFrameFixture' ].
		self assert: (frame frameValues at: 'method' ifAbsent: [ nil ]) notNil.
		method := frame method.
		self assert: method notNil.
		self assert: method selector equals: #suspendedFrameFixture.
		self assert: (client invoke: method selector: #sourceCode arguments: #())
			equals: 'suspendedFrameFixture ^ 1 / 0'.
		self assert: method ast notNil.
		self assert: startedSession identicalTo: session.
		session terminate.
		self deny: (callSemaphore waitTimeoutMilliseconds: 5000)
	] ensure: [
		(PRCEditFixture includesSelector: #suspendedFrameFixture)
			ifTrue: [ PRCEditFixture removeSelector: #suspendedFrameFixture ] ]
]

{ #category : 'tests' }
PRCDebugSessionTest >> testReplacedFrameKeepsTheExecutingMethod [
	| original protocol session frame method current |

	original := (PRCEditFixture methodDictionary at: #value) sourceCode.
	protocol := (PRCEditFixture methodDictionary at: #value) protocolName.
	[
		PRCEditFixture compile: 'value ^ 1 / 0' classified: protocol.
		self startEditDebugCall.
		session := self waitForSession.
		PRCEditFixture compile: 'value ^ 42' classified: protocol.
		frame := session frames detect: [ :each | each selector = 'value' ].
		self assert: (frame frameValues at: 'method' ifAbsent: [ nil ]) notNil.
		method := frame method.
		self assert: (client invoke: method selector: #sourceCode arguments: #())
			equals: 'value ^ 1 / 0'.
		current := (client environment at: #PRCEditFixture) >> #value.
		self deny: method prcReference identifier = current prcReference identifier.
		self assert: method ast notNil.
		session terminate.
		self deny: (callSemaphore waitTimeoutMilliseconds: 5000)
	] ensure: [ PRCEditFixture compile: original classified: protocol ]
]

{ #category : 'tests' }
PRCDebugSessionTest >> testRestartReSignalsIntoAFreshSession [
	| first second |
	self startDebugCall.
	first := self waitForSession.
	first restart: first frames first.
	first proceed.
	self deny: ( sessionSemaphore waitTimeoutMilliseconds: 5000 ).
	second := startedSession.
	self deny: second == first.
	self assert: second isLive.
	second terminate.
	self deny: ( callSemaphore waitTimeoutMilliseconds: 5000 ).
	self assert: ( callResult at: 2 ) code equals: 'DebugTerminated'
]

{ #category : 'tests' }
PRCDebugSessionTest >> testReturnValueAnswersThePendingCall [
	| session |
	self startDebugCall.
	session := self waitForSession.
	session returnExpression: '42' from: session frames first.
	self deny: ( callSemaphore waitTimeoutMilliseconds: 5000 ).
	self assert: ( callResult at: 1 ) equals: 42.
	self deny: session isLive.
	self assert: session frames isEmpty
]

{ #category : 'tests' }
PRCDebugSessionTest >> testStepOverKeepsTheSessionLive [
	| session |
	self startDebugCall.
	session := self waitForSession.
	session stepOver: session frames first.
	self assert: session isLive
]

{ #category : 'tests' }
PRCDebugSessionTest >> testSuccessfulCommandStillDeliversItsResult [
	| code results |

	code := SpCodePresenter new.
	code beForObject: (client environment at: #Object).
	code environment: client environment.
	results := OrderedCollection new.
	(SpCodeSelectionCommand forContext: code)
		evaluate: '1 + 2'
		andDo: [ :each | results add: each ].
	self assert: results asArray equals: #(3)
]

{ #category : 'tests' }
PRCDebugSessionTest >> testTerminateAnswersThePendingCall [
	| session error |
	self startDebugCall.
	session := self waitForSession.
	session terminate.
	self deny: ( callSemaphore waitTimeoutMilliseconds: 5000 ).
	error := callResult at: 2.
	self assert: ( error isKindOf: PRCRemoteError ).
	self assert: error code equals: 'DebugTerminated'.
	self deny: session isLive
]

{ #category : 'tests' }
PRCDebugSessionTest >> testTerminatingPrintItLeavesTextUnchangedWithoutAnotherDebugger [

	self assertUncaughtCommandCancellation: [ :code |
		(SpCodePrintItCommand forContext: code) execute ]
]

{ #category : 'tests' }
PRCDebugSessionTest >> testTerminationDoesNotSubmitAnotherDebugger [
	| session failure handler manager |

	client autoDebugFailures: true.
	self startEvaluationCallFor: 'Object allClassesAndTraits'.
	session := self waitForSession.
	session terminate.
	self deny: (callSemaphore waitTimeoutMilliseconds: 5000).
	failure := callResult at: 2.
	self assert: failure code equals: 'DebugTerminated'.
	handler := PRCDisconnectionErrorHandlerFixture new.
	handler handleError: failure log: false.
	self assert: handler submitted isEmpty.
	manager := PRCDisconnectionUIManagerFixture new.
	manager handleError: failure.
	self assert: manager submitted isEmpty.
	self assert: (callResult at: 1) isNil.
	self assert: client pendingCount equals: 0.
	self assert: client remoteDebugSessions isEmpty.
	self assert: client isRunning.
	self assert: (client remoteEvaluate: '1 + 2' on: (client environment at: #Object))
		equals: #('ok' 3)
]

{ #category : 'tests' }
PRCDebugSessionTest >> testUncaughtCancellationSkipsTheResultContinuation [
	| results |

	results := OrderedCollection new.
	self assertUncaughtCommandCancellation: [ :code |
		(SpCodeSelectionCommand forContext: code)
			evaluate: code selectedTextOrLine
			andDo: [ :each | results add: each ] ].
	self assert: results isEmpty
]

{ #category : 'tests' }
PRCDebugSessionTest >> testUncaughtDoItCancellationDoesNotFallThrough [

	self assertUncaughtCommandCancellation: [ :code |
		(SpCodeDoItCommand forContext: code) execute ]
]

{ #category : 'tests' }
PRCDebugSessionTest >> testUncaughtPrintItCancellationDoesNotFallThrough [

	self assertUncaughtCommandCancellation: [ :code |
		(SpCodePrintItCommand forContext: code) execute ]
]

{ #category : 'tests' }
PRCDebugSessionTest >> testUnknownSessionIsRejected [
	self should: [
		client
			call: 'Debug.sessionStack'
			with: ( Dictionary newFrom: { 'sessionId' -> 'missing'. 'start' -> 1. 'count' -> 8 } )
			timeoutMilliseconds: 3000 ]
		raise: Error
]

{ #category : 'tests' }
PRCDebugSessionTest >> waitForSession [
	self deny: ( sessionSemaphore waitTimeoutMilliseconds: 5000 ).
	startedSession ifNil: [ self fail: 'No live debug session was delivered' ].
	^ startedSession
]
