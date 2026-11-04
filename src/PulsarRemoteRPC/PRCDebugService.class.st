"Opt-in test failure capture with bounded, session-owned live stops."
Class {
	#name : #PRCDebugService,
	#superclass : #Object,
	#instVars : [ 'stops', 'sessions', 'lock', 'pauseMilliseconds' ],
	#category : #'PulsarRemoteRPC-Debug',
	#package : #PulsarRemoteRPC
}

{ #category : #registration }
PRCDebugService class >> installOn: aDispatcher [
	^ self new installOn: aDispatcher
]

{ #category : #initialization }
PRCDebugService >> initialize [
	super initialize.
	stops := Dictionary new.
	sessions := IdentitySet new.
	lock := Mutex new.
	pauseMilliseconds := 60000
]

{ #category : #registration }
PRCDebugService >> installOn: aDispatcher [
	aDispatcher
		register: 'Debug.startTest' withSessionDo: [ :parameters :session |
			self startTest: parameters in: session ];
		register: 'Debug.release' withSessionDo: [ :identifier :session |
			self release: identifier in: session ].
	^ self
]

{ #category : #accessing }
PRCDebugService >> activeCount [
	^ lock critical: [ stops size ]
]

{ #category : #accessing }
PRCDebugService >> pauseMilliseconds: anInteger [
	(anInteger isInteger and: [ anInteger > 0 ])
		ifFalse: [ self error: 'Invalid debug pause duration' ].
	pauseMilliseconds := anInteger
]

{ #category : #operations }
PRCDebugService >> startTest: parameters in: session [
	| className selectorName testClass selector runId |
	(parameters isKindOf: Dictionary)
		ifFalse: [ self error: 'Expected debug test parameters' ].
	className := parameters at: 'class' ifAbsent: [ nil ].
	selectorName := parameters at: 'selector' ifAbsent: [ nil ].
	((className isString and: [ className isEmpty not ]) and: [
		selectorName isString and: [ selectorName isEmpty not ] ])
		ifFalse: [ self error: 'Expected test class and selector strings' ].
	testClass := Smalltalk allClasses
		detect: [ :each | each name asString = className ]
		ifNone: [ self error: 'Unknown test class: ', className ].
	(testClass inheritsFrom: TestCase)
		ifFalse: [ self error: 'Class is not a TestCase subclass' ].
	selector := testClass testSelectors
		detect: [ :each | each asString = selectorName ]
		ifNone: [ self error: 'Unknown test selector: ', selectorName ].
	session isRunning ifFalse: [ self error: 'RPC connection closed' ].
	self watch: session.
	runId := UUID new asString.
	[ self run: testClass selector: selector runId: runId in: session ]
		forkAt: Processor userBackgroundPriority.
	^ Dictionary newFrom: { 'runId' -> runId }
]

{ #category : #execution }
PRCDebugService >> run: testClass selector: selector runId: runId in: session [
	| result suite |
	result := PRCDebugTestResult new.
	result onCaseException: [ :exception :test |
		self pauseFor: exception test: test runId: runId in: session ].
	suite := TestSuite new.
	suite addTest: (testClass selector: selector).
	[ suite run: result.
		session isRunning ifTrue: [
			[ session notify: 'Debug.completed' with: (Dictionary newFrom: {
				'runId' -> runId.
				'class' -> testClass name asString.
				'selector' -> selector asString.
				'passed' -> result passedCount.
				'failures' -> result failures size.
				'errors' -> result errors size }) ]
				on: Error do: [ :ignored | ] ] ]
		on: Error do: [ :ignored | ]
]

{ #category : #execution }
PRCDebugService >> pauseFor: exception test: test runId: runId in: session [
	| stop identifier registered reason |
	identifier := UUID new asString.
	stop := PRCDebugStop identifier: identifier session: session
		context: exception signalerContext.
	registered := lock critical: [
		session isRunning ifFalse: [ false ] ifTrue: [
			stops at: identifier put: stop.
			true ] ].
	registered ifFalse: [ ^ self ].
	reason := (exception isKindOf: TestFailure) ifTrue: [ 'failure' ] ifFalse: [ 'error' ].
	[ session notify: 'Debug.stopped' with: (Dictionary newFrom: {
		'runId' -> runId. 'stopId' -> identifier.
		'class' -> test class name asString. 'selector' -> test selector asString.
		'reason' -> reason. 'message' -> exception messageText }) ]
		on: Error do: [ :ignored | self removeAndRelease: stop. ^ self ].
	stop waitForMilliseconds: pauseMilliseconds.
	self removeAndRelease: stop
]

{ #category : #operations }
PRCDebugService >> release: identifier in: session [
	| stop |
	(identifier isString and: [ identifier isEmpty not ])
		ifFalse: [ self error: 'Expected a debug stop ID string' ].
	stop := lock critical: [
		| found |
		found := stops at: identifier ifAbsent: [ self error: 'Unknown debug stop' ].
		found session == session ifFalse: [ self error: 'Debug stop belongs to another session' ].
		stops removeKey: identifier.
		found ].
	^ stop release
]

{ #category : #lifecycle }
PRCDebugService >> removeAndRelease: stop [
	lock critical: [
		(stops at: stop identifier ifAbsent: [ nil ]) == stop
			ifTrue: [ stops removeKey: stop identifier ] ].
	stop release
]

{ #category : #lifecycle }
PRCDebugService >> watch: session [
	| added |
	added := lock critical: [
		(sessions includes: session) ifTrue: [ false ] ifFalse: [
			sessions add: session.
			true ] ].
	added ifTrue: [ session addOnClose: [ self releaseStopsFor: session ] ]
]

{ #category : #lifecycle }
PRCDebugService >> releaseStopsFor: session [
	| owned |
	owned := lock critical: [
		sessions remove: session ifAbsent: [ ].
		owned := (stops values select: [ :each | each session == session ]) asArray.
		owned do: [ :each | stops removeKey: each identifier ].
		owned ].
	owned do: [ :each | each release ]
]
