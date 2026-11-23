"
Optional target-side SUnit runner. Tests execute in the target image and return copied, structured summaries. A session-aware run can notify the client of progress as cases finish.

Target image:
    PRCTestService installOn: server dispatcher.

Client image:
    remote dispatcher register: 'Tests.progress' do: [ :event | Transcript show: event printString ].

Use Tests.run with validated class and selector parameters; consult the README for the request shape and result fields.
"
Class {
	#name : 'PRCTestService',
	#superclass : 'Object',
	#category : 'PulsarRemoteRPC-Server',
	#package : 'PulsarRemoteRPC-Server'
}

{ #category : 'registration' }
PRCTestService class >> installOn: aDispatcher [
	"Install the optional Tests.run request handler on the target dispatcher. The client may register Tests.progress on its own dispatcher before running a suite."
	^ self new installOn: aDispatcher
]

{ #category : 'registration' }
PRCTestService >> installOn: aDispatcher [
	aDispatcher register: 'Tests.run' withSessionDo: [ :parameters :session |
		self run: parameters in: session ].
	^ self
]

{ #category : 'operations' }
PRCTestService >> run: parameters [
	^ self run: parameters in: nil
]

{ #category : 'operations' }
PRCTestService >> run: parameters in: session [
	"Run a test class or one selected selector in the target image.
        Parameters contain class, optional selector and optional runId strings.
        Report Tests.progress after each case when a session is present, then
        answer copied run, passed, skipped, failures and errors counts/lists.
        The request remains pending until the suite finishes."
	| className selectorName runId testClass selector suite result completed total |
	(parameters isKindOf: Dictionary)
		ifFalse: [ PRCInvalidParametersError signal: 'Expected test parameters' ].
	className := parameters at: 'class' ifAbsent: [ nil ].
	(className isString and: [ className isEmpty not ])
		ifFalse: [ PRCInvalidParametersError signal: 'Expected a test class name string' ].
	selectorName := parameters at: 'selector' ifAbsent: [ nil ].
	(selectorName isNil or: [ selectorName isString and: [ selectorName isEmpty not ] ])
		ifFalse: [ PRCInvalidParametersError signal: 'Expected a test selector string' ].
	runId := parameters at: 'runId' ifAbsent: [ nil ].
	(runId isNil or: [ runId isString and: [ runId isEmpty not ] ])
		ifFalse: [ PRCInvalidParametersError signal: 'Expected a run ID string' ].
	runId ifNil: [ runId := UUID new asString ].
	testClass := Smalltalk allClasses
		detect: [ :each | each name asString = className ]
		ifNone: [ PRCInvalidTargetError signal: 'Unknown test class: ', className ].
	(testClass inheritsFrom: TestCase)
		ifFalse: [ PRCInvalidTargetError signal: 'Class is not a TestCase subclass' ].
	selectorName ifNil: [ suite := testClass suite ] ifNotNil: [
		selector := testClass testSelectors
			detect: [ :each | each asString = selectorName ]
			ifNone: [ PRCInvalidTargetError signal: 'Unknown test selector: ', selectorName ].
		suite := TestSuite new.
		suite addTest: (testClass selector: selector) ].
	total := suite tests size.
	completed := 0.
	result := PRCProgressTestResult new.
	result onCaseFinished: [ :aTest :current |
		completed := completed + 1.
		session ifNotNil: [ session notify: 'Tests.progress' with: (Dictionary newFrom: {
			'runId' -> runId.
			'class' -> className.
			'selector' -> aTest selector asString.
			'completed' -> completed.
			'total' -> total.
			'status' -> (self statusOf: aTest in: current) }) ] ].
	suite run: result.
	^ Dictionary newFrom: {
		'runId' -> runId.
		'class' -> className.
		'run' -> result runCount.
		'passed' -> result passedCount.
		'skipped' -> result skippedCount.
		'failures' -> (((result failures collect: [ :each | each selector asString ]) asSortedCollection) asArray).
		'errors' -> (((result errors collect: [ :each | each selector asString ]) asSortedCollection) asArray) }
]

{ #category : 'results' }
PRCTestService >> statusOf: aTest in: result [
	(result errors includes: aTest) ifTrue: [ ^ 'error' ].
	(result failures includes: aTest) ifTrue: [ ^ 'failed' ].
	(result expectedDefects includes: aTest) ifTrue: [ ^ 'expectedFailure' ].
	(result unexpectedPasses includes: aTest) ifTrue: [ ^ 'unexpectedPass' ].
	(result skipped includes: aTest) ifTrue: [ ^ 'skipped' ].
	^ 'passed'
]
