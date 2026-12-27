Class {
	#name : 'PRCGilWaitTest',
	#superclass : 'TestCase',
	#instVars : [
		'server',
		'client'
	],
	#category : 'PulsarRemoteRPC-Tests',
	#package : 'PulsarRemoteRPC-Tests'
}

{ #category : 'helpers' }
PRCGilWaitTest >> assertDebuggerClosesOnPeerDisconnect: peerDisconnect presenterClass: presenterClass [
	| started done closed remoteSession caller failure presenter window application before closeStart |

	started := Semaphore new.
	done := Semaphore new.
	closed := Semaphore new.
	application := PulsarApplication running.
	before := self withGtk: [ application windows copy ].
	server dispatcher register: 'closeDebugBoom' do: [ :ignored | 1 / 0 ].
	client onDebugStarted: [ :session | remoteSession := session. started signal ].
	caller := [
		[ client call: 'closeDebugBoom' with: nil debug: true ]
			on: Error do: [ :e | failure := e ].
		done signal
	] forkAt: Processor userBackgroundPriority.
	[
		self deny: (started waitTimeoutMilliseconds: 3000).
		presenterClass = PRCRemoteDebugger
			ifTrue: [
				presenter := remoteSession openDebugger.
				window := presenter ]
			ifFalse: [
				self withGtk: [
					presenter := presenterClass newApplication: application.
					presenter session: remoteSession.
					window := presenter open ] ].
		self withGtk: [
			window isClosed
				ifTrue: [ closed signal ]
				ifFalse: [ window whenClosedDo: [ closed signal ] ] ].
		peerDisconnect
			ifTrue: [ server sessions first close ]
			ifFalse: [ client close ].
		self deny: (done waitTimeoutMilliseconds: 3000).
		self deny: (closed waitTimeoutMilliseconds: 5000).
		closeStart := Time millisecondClockValue.
		[ (application windows includes: presenter) and: [ (Time millisecondsSince: closeStart) < 2000 ] ]
			whileTrue: [ (Delay forMilliseconds: 5) wait ].
		self deny: remoteSession isLive.
		self assert: remoteSession announcer subscriptions isEmpty.
		self assert: client remoteDebugSessions isEmpty.
		self assert: (PulsarErrorHandler isExpectedDisconnection: failure).
		self withGtk: [
			PulsarErrorHandler new handleError: failure log: false.
			self assert: application windows equals: before ].
		self assert: client pendingCount equals: 0
	] ensure: [
		client close.
		window ifNotNil: [ self withGtk: [ window close ] ].
		caller isTerminated ifFalse: [ caller terminate ] ]
]

{ #category : 'helpers' }
PRCGilWaitTest >> failSessionEnd: anAnnouncement [

	Error signal: 'Expected failing end subscriber'
]

{ #category : 'helpers' }
PRCGilWaitTest >> newRegisteredRemoteSession [

	^ PRCRemoteDebugSession
		on: (Dictionary newFrom: { 'sessionId' -> 'registry-test'. 'requestId' -> 1 })
		connection: client
]

{ #category : 'tests' }
PRCGilWaitTest >> setUp [

	super setUp.
	server := PRCServer new.
	server dispatcher register: 'gilEcho' do: [ :value | value ].
	server startOnPort: 0.
	client := PRCConnection connectTo: '127.0.0.1' port: server port dispatcher: PRCDispatcher new.
	client autoDebugFailures: false.
	client prefetchEnabled: false
]

{ #category : 'tests' }
PRCGilWaitTest >> tearDown [

	client ifNotNil: [ client close ].
	server ifNotNil: [ server stop ].
	super tearDown
]

{ #category : 'tests' }
PRCGilWaitTest >> testAlreadyEndedSessionDoesNotOpenAWindow [
	| session presenter application before |

	session := self newRegisteredRemoteSession.
	session markEnded.
	application := PulsarApplication running.
	self withGtk: [
		before := application windows copy.
		presenter := PRCRemoteDebugger newApplication: application.
		presenter session: session.
		self assert: presenter open isNil.
		self assert: application windows equals: before ].
	self assert: session announcer subscriptions isEmpty
]

{ #category : 'tests' }
PRCGilWaitTest >> testClosingEvaluatedPrintItDoesNotOpenReplacementDebugger [
	| application before opened ended done remoteSession presenter code command source caller handler openingFailure closeStart successes failures |

	application := PulsarApplication running.
	before := self withGtk: [ application windows copy ].
	opened := Semaphore new.
	ended := Semaphore new.
	done := Semaphore new.
	source := 'Object allClassesAndTraits'.
	client autoDebugFailures: true.
	code := self withGtk: [
		SpCodePresenter new
			beForObject: (client environment at: #Object);
			environment: client environment;
			text: source;
			selectAll;
			yourself ].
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
	command := SpCodePrintItCommand forContext: code.
	handler := PRCDisconnectionErrorHandlerFixture new.
	client onDebugStarted: [ :session |
		remoteSession := session.
		session announcer
			when: PRCRemoteDebugSessionEnded
			do: [ :ignored | ended signal ]
			for: self.
		[
			[ presenter := session openDebugger ]
				on: Error do: [ :e | openingFailure := e ].
			opened signal
		] forkAt: Processor userBackgroundPriority ].
	caller := [
		Processor activeProcess errorHandler: handler.
		[ command execute ] ensure: [ done signal ]
	] forkAt: Processor userBackgroundPriority.
	[
		self deny: (opened waitTimeoutMilliseconds: 5000)
			description: 'Remote debugger did not open'.
		openingFailure ifNotNil: [ openingFailure signal ].
		self assert: remoteSession isLive.
		self withGtk: [ presenter close ].
		self deny: (done waitTimeoutMilliseconds: 5000)
			description: 'Print It caller did not finish'.
		self deny: (ended waitTimeoutMilliseconds: 5000)
			description: 'Remote session did not end after close'.
		self assert: handler submitted isEmpty.
		self assert: handler logged isEmpty.
		self assert: successes isEmpty.
		self assert: failures size equals: 1.
		self assert: (failures first error isKindOf: PRCRemoteDebugTerminated).
		self deny: remoteSession isLive.
		self assert: client pendingCount equals: 0.
		self assert: client remoteDebugSessions isEmpty.
		self assert: client isRunning.
		self assert: code text asString equals: source.
		closeStart := Time millisecondClockValue.
		[ (application windows includes: presenter)
			and: [ (Time millisecondsSince: closeStart) < 2000 ] ]
			whileTrue: [ (Delay forMilliseconds: 5) wait ].
		self withGtk: [ self assert: application windows equals: before ].
		self assert: (client remoteEvaluate: '1 + 2' on: (client environment at: #Object))
			equals: #('ok' 3).
		3 timesRepeat: [
			| delivered |

			delivered := Semaphore new.
			self withGtk: [ GRunLoop enterSystem: [ delivered signal ] ].
			self deny: (delivered waitTimeoutMilliseconds: 2000)
				description: 'GTK-to-system dispatch did not deliver' ]
	] ensure: [
		code announcer unsubscribe: self.
		remoteSession ifNotNil: [
			remoteSession unsubscribe: self.
			remoteSession terminate ].
		client close.
		presenter ifNotNil: [
			presenter isClosed ifFalse: [ self withGtk: [ presenter close ] ] ].
		caller isTerminated ifFalse: [ caller terminate ] ]
]

{ #category : 'tests' }
PRCGilWaitTest >> testClosingRemoteDebuggerKeepsGtkToSystemDispatchAlive [
	"A remote call originating on GTK must release that callback when its debugger closes."
	| opened done ended presenter remoteSession caller failure application before |

	application := PulsarApplication running.
	before := self withGtk: [ application windows copy ].
	opened := Semaphore new.
	done := Semaphore new.
	ended := Semaphore new.
	server dispatcher register: 'closeGtkDebugBoom' do: [ :ignored | 1 / 0 ].
	client onDebugStarted: [ :session |
		remoteSession := session.
		session announcer
			when: PRCRemoteDebugSessionEnded
			do: [ :ignored | ended signal ]
			for: self.
		[
			presenter := session openDebugger.
			opened signal
		] forkAt: Processor userBackgroundPriority ].
	caller := [
		[
			GRunLoop defer: [
				[ client call: 'closeGtkDebugBoom' with: nil debug: true ]
					on: PRCRemoteError
					do: [ :e | failure := e ] ]
		] ensure: [ done signal ]
	] forkAt: Processor userBackgroundPriority.
	[
		self deny: (opened waitTimeoutMilliseconds: 5000)
			description: 'Remote debugger did not open'.
		self withGtk: [ presenter close ].
		self deny: (done waitTimeoutMilliseconds: 5000)
			description: 'GTK caller did not resume after debugger close'.
		self deny: (ended waitTimeoutMilliseconds: 5000)
			description: 'Remote session did not finish closing'.
		self assert: failure code equals: 'DebugTerminated'.
		self deny: remoteSession isLive.
		self assert: client remoteDebugSessions isEmpty.
		self assert: client pendingCount equals: 0.
		5 timesRepeat: [
			| delivered |
			delivered := Semaphore new.
			self withGtk: [ GRunLoop enterSystem: [ delivered signal ] ].
			self deny: (delivered waitTimeoutMilliseconds: 2000)
				description: 'GTK-to-system dispatch stopped after close' ].
		self withGtk: [ self assert: application windows equals: before ]
	] ensure: [
		remoteSession ifNotNil: [ remoteSession unsubscribe: self ].
		client close.
		presenter ifNotNil: [
			presenter isClosed ifFalse: [ self withGtk: [ presenter close ] ] ].
		caller isTerminated ifFalse: [ caller terminate ] ]
]

{ #category : 'tests' }
PRCGilWaitTest >> testColdCatalogFromGtk [
	| includesPrint |

	includesPrint := self withGtk: [
		| facade |
		facade := client environment at: #Object.
		facade prcInvalidateCatalog.
		facade selectors includes: #printString ].
	self assert: includesPrint
]

{ #category : 'tests' }
PRCGilWaitTest >> testDebuggerColdReadsAndRefreshFromGtk [
	| started done remoteSession caller failure frameCount source |

	remoteSession := nil.
	failure := nil.
	source := nil.
	started := Semaphore new.
	done := Semaphore new.
	server dispatcher register: 'gilDebugBoom' do: [ :ignored | 1 / 0 ].
	client onDebugStarted: [ :session | remoteSession := session. started signal ].
	caller := [
		[ client call: 'gilDebugBoom' with: nil timeoutMilliseconds: 20 debug: true ]
			on: Error do: [ :e | failure := e ].
		done signal
	] forkAt: Processor userBackgroundPriority.
	[
		self deny: (started waitTimeoutMilliseconds: 2000).
		frameCount := self withGtk: [
			| frames model |
			model := PRCRemoteDebuggerModel newEnvironment: PvEnvironmentModel onSystem entity: remoteSession.
			self deny: model stack isEmpty.
			frames := remoteSession frames.
			source := frames last sourceCode.
			remoteSession refreshFrames.
			remoteSession frames size ].
		self assert: frameCount > 0.
		self assert: source notNil.
		self assert: remoteSession isLive.
		self assert: (done waitTimeoutMilliseconds: 50).
		self withGtk: [ remoteSession terminate ].
		self deny: (done waitTimeoutMilliseconds: 2000).
		self assert: failure code equals: 'DebugTerminated'.
		self assert: server sessions first debugSessions isEmpty.
		self assert: client pendingCount equals: 0
	] ensure: [
		remoteSession ifNotNil: [ remoteSession terminate ].
		caller isTerminated ifFalse: [ caller terminate ] ]
]

{ #category : 'tests' }
PRCGilWaitTest >> testDebuggerStepAndProceedFromGtk [
	| started done remoteSession caller failure |

	remoteSession := nil.
	failure := nil.
	started := Semaphore new.
	done := Semaphore new.
	server dispatcher register: 'gilDebugStep' do: [ :ignored | 1 / 0 ].
	client onDebugStarted: [ :session | remoteSession := session. started signal ].
	caller := [
		[ client call: 'gilDebugStep' with: nil timeoutMilliseconds: 20 debug: true ]
			on: Error do: [ :e | failure := e ].
		done signal
	] forkAt: Processor userBackgroundPriority.
	[
		self deny: (started waitTimeoutMilliseconds: 2000).
		self withGtk: [
			| frames |
			frames := remoteSession frames.
			self deny: frames isEmpty.
			remoteSession stepOver: frames first.
			"Stepping a signal frame may reach the request boundary; reload may be empty."
			remoteSession frames ].
		self assert: remoteSession isLive description: 'Step ended the session'.
		self withGtk: [ remoteSession proceed ].
		self deny: (done waitTimeoutMilliseconds: 2000).
		self assert: failure code equals: 'HandlerError'.
		self deny: remoteSession isLive.
		self assert: server sessions first debugSessions isEmpty
	] ensure: [
		remoteSession ifNotNil: [ remoteSession terminate ].
		caller isTerminated ifFalse: [ caller terminate ] ]
]

{ #category : 'tests' }
PRCGilWaitTest >> testFastTimedCallFromGtk [

	self assert: (self withGtk: [
		client call: 'gilEcho' with: 42 timeoutMilliseconds: 1000 ]) equals: 42.
	self assert: client pendingCount equals: 0.
	self assert: client timeoutScheduler size equals: 0
]

{ #category : 'tests' }
PRCGilWaitTest >> testLateSessionRegistrationIsRejected [

	client close.
	self deny: self newRegisteredRemoteSession isLive.
	self assert: client remoteDebugSessions isEmpty
]

{ #category : 'tests' }
PRCGilWaitTest >> testPendingCallGetsExplicitLocalCloseFailure [
	| gate pending |

	gate := Semaphore new.
	server dispatcher register: 'closeBlocked' do: [ :ignored | gate wait. true ].
	[
		pending := client request: 'closeBlocked' with: nil.
		client close.
		self should: [ pending wait ] raise: PRCLocalConnectionClosed.
		self assert: client pendingCount equals: 0
	] ensure: [ gate signal ]
]

{ #category : 'tests' }
PRCGilWaitTest >> testRawPendingWaitFromGtk [

	self assert: (self withGtk: [
		(client request: 'gilEcho' with: 42) waitForMilliseconds: 1000 ]) equals: 42.
	self assert: client timeoutScheduler size equals: 0
]

{ #category : 'tests' }
PRCGilWaitTest >> testRealTimeoutFromGtk [
	| gate measurement |

	gate := Semaphore new.
	server dispatcher register: 'gilBlocked' do: [ :ignored | gate wait. true ].
	[
		measurement := self withGtk: [
			| start timedOut |
			start := Time millisecondClockValue.
			timedOut := false.
			[ client call: 'gilBlocked' with: nil timeoutMilliseconds: 40 ]
				on: PRCCallTimeout do: [ :e | timedOut := true ].
			{ timedOut. Time millisecondsSince: start } ].
		self assert: measurement first.
		self assert: measurement second >= 30.
		self assert: measurement second < 2000.
		self assert: client pendingCount equals: 0.
		self assert: client timeoutScheduler size equals: 0
	] ensure: [ gate signal ]
]

{ #category : 'tests' }
PRCGilWaitTest >> testRegistrationAndCloseCanRace [
	| lock registering closing done gate session |

	lock := (PRCConnection slotNamed: #stateLock) read: client.
	done := Semaphore new.
	gate := Semaphore new.
	lock critical: [
		registering := [
			gate wait.
			[ session := self newRegisteredRemoteSession ] ensure: [ done signal ]
		] fork.
		closing := [
			gate wait.
			[ client close ] ensure: [ done signal ]
		] fork.
		gate signal; signal ].
	[
		2 timesRepeat: [ self deny: (done waitTimeoutMilliseconds: 3000) ].
		self deny: session isLive.
		self assert: client remoteDebugSessions isEmpty
	] ensure: [
		{ registering. closing } do: [ :each |
			each isTerminated ifFalse: [ each terminate ] ] ]
]

{ #category : 'tests' }
PRCGilWaitTest >> testRemoteDebuggerClosesOnLocalClose [

	self assertDebuggerClosesOnPeerDisconnect: false presenterClass: PRCRemoteDebugger
]

{ #category : 'tests' }
PRCGilWaitTest >> testRemoteDebuggerClosesOnPeerDisconnect [

	self assertDebuggerClosesOnPeerDisconnect: true presenterClass: PRCRemoteDebugger
]

{ #category : 'tests' }
PRCGilWaitTest >> testRemoteDebuggerEndsDuringWindowOpening [

	self assertDebuggerClosesOnPeerDisconnect: false presenterClass: PRCRemoteDebuggerOpeningFixture
]

{ #category : 'tests' }
PRCGilWaitTest >> testRemoteSessionEndReleasesRegistry [
	| session |

	session := self newRegisteredRemoteSession.
	session markEnded.
	self assert: client remoteDebugSessions isEmpty
]

{ #category : 'tests' }
PRCGilWaitTest >> testRemoteSessionRegistryEndsOnClose [
	| session |

	session := self newRegisteredRemoteSession.
	self assert: client remoteDebugSessions size equals: 1.
	client registerRemoteDebugSession: session.
	self assert: client remoteDebugSessions size equals: 1.
	client close.
	self deny: session isLive.
	self assert: client remoteDebugSessions isEmpty
]

{ #category : 'tests' }
PRCGilWaitTest >> testSharedDispatcherRegistersOnArrivingConnection [
	| other shared session |

	shared := PRCDispatcher new.
	other := PRCConnection connectTo: '127.0.0.1' port: server port dispatcher: shared.
	[
		other onDebugStarted: [ :remote | session := remote ].
		shared dispatch: 'Debug.started'
			with: (Dictionary newFrom: { 'sessionId' -> 'arriving'. 'requestId' -> 1 })
			in: client.
		self assert: session connection identicalTo: client.
		self assert: (client remoteDebugSessions anySatisfy: [ :each | each == session ]).
		self assert: other remoteDebugSessions isEmpty
	] ensure: [ other close ]
]

{ #category : 'tests' }
PRCGilWaitTest >> testSocketWriteCloseBecomesExpectedRPCFailure [

	(PRCConnection slotNamed: #frame) write: PRCWriteCloseFrameFixture new to: client.
	self should: [ client request: 'gilEcho' with: 42 ] raise: PRCConnectionClosed.
	self deny: client isRunning.
	self assert: client pendingCount equals: 0
]

{ #category : 'tests' }
PRCGilWaitTest >> testSubscriberFailureDoesNotAbortClose [
	| first second |

	first := self newRegisteredRemoteSession.
	second := self newRegisteredRemoteSession.
	first when: PRCRemoteDebugSessionEnded send: #failSessionEnd: to: self.
	client close.
	self deny: first isLive.
	self deny: second isLive.
	self assert: client remoteDebugSessions isEmpty.
	self assert: client pendingCount equals: 0.
	self assert: (PRCSystemHealth report at: 'liveSessions') <= 1
]

{ #category : 'tests' }
PRCGilWaitTest >> withGtk: aBlock [
	"Capture failures inside the callback, not in GtkRunLoop's exception-forking boundary."
	| done worker result failure onGil timedOut |

	GRunLoop current ifNil: [ self skip ].
	done := Semaphore new.
	result := nil.
	failure := nil.
	onGil := false.
	worker := [
		[ GRunLoop defer: [
			[
				onGil := GRunLoop current naturalRunner isInGILWorkerContext.
				result := aBlock value
			] on: Exception do: [ :e | failure := e ] ] ]
			ensure: [ done signal ]
	] forkAt: Processor userBackgroundPriority.
	timedOut := done waitTimeoutMilliseconds: 5000.
	timedOut ifTrue: [
		worker terminate.
		self fail: 'GTK RPC check exceeded its off-GIL watchdog' ].
	self assert: onGil description: 'The test did not execute on the GIL worker'.
	failure ifNotNil: [ failure signal ].
	^ result
]
