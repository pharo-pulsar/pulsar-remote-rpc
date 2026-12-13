Class {
	#name : 'PRCRemoteDebugLifecycleTest',
	#superclass : 'TestCase',
	#instVars : [
		'session',
		'running',
		'failCalls',
		'peerLive',
		'cleanup',
		'calls'
	],
	#category : 'PulsarRemoteRPC-Tests',
	#package : 'PulsarRemoteRPC-Tests'
}

{ #category : 'testing' }
PRCRemoteDebugLifecycleTest >> call: methodName with: parameters timeoutMilliseconds: milliseconds [

	calls add: methodName.
	running ifFalse: [ PRCConnectionClosed signal: 'closed test connection' ].
	failCalls ifTrue: [ PRCCallTimeout signal: 'test timeout' ].
	methodName = 'Debug.sessionStatus' ifTrue: [ ^ peerLive ].
	methodName = 'Debug.sessionTerminate' ifTrue: [ peerLive := false ].
	^ true
]

{ #category : 'testing' }
PRCRemoteDebugLifecycleTest >> forgetDebugCleanup: aSession [

	cleanup remove: aSession ifAbsent: [ ]
]

{ #category : 'testing' }
PRCRemoteDebugLifecycleTest >> forgetRemoteDebugSession: aSession [

	^ self
]

{ #category : 'testing' }
PRCRemoteDebugLifecycleTest >> isRunning [

	^ running
]

{ #category : 'testing' }
PRCRemoteDebugLifecycleTest >> registerRemoteDebugSession: aSession [

	^ self
]

{ #category : 'testing' }
PRCRemoteDebugLifecycleTest >> retainDebugCleanup: aSession [

	(cleanup includes: aSession) ifFalse: [ cleanup add: aSession ]
]

{ #category : 'running' }
PRCRemoteDebugLifecycleTest >> setUp [

	super setUp.
	running := true.
	failCalls := true.
	peerLive := true.
	cleanup := OrderedCollection new.
	calls := OrderedCollection new.
	session := PRCRemoteDebugSession
		on: (Dictionary newFrom: { 'sessionId' -> 'test-debug-session'. 'requestId' -> 1 })
		connection: self
]

{ #category : 'tests' }
PRCRemoteDebugLifecycleTest >> testCachedFrameValuesSurviveSessionEnd [
	| context values |

	context := PRCRemoteContext on: session descriptor: (Dictionary newFrom: {
		'frameId' -> 1. 'index' -> 1. 'class' -> 'Object'. 'selector' -> 'yourself' }).
	values := Dictionary newFrom: { 'source' -> 'yourself ^ self'. 'receiver' -> 42 }.
	context metadata at: #frameValues put: values.
	session markEnded.
	self assert: context frameValues identicalTo: values.
	self assert: context sourceCode equals: 'yourself ^ self'.
	self assert: context receiver equals: 42.
	self assert: calls isEmpty
]

{ #category : 'tests' }
PRCRemoteDebugLifecycleTest >> testConnectionLossEndsLocalSession [

	running := false.
	self should: [ session frames ] raise: PRCConnectionClosed.
	self deny: session isLive.
	self assert: cleanup isEmpty
]

{ #category : 'tests' }
PRCRemoteDebugLifecycleTest >> testEndedFrameValuesAreLocal [
	| context |

	context := PRCRemoteContext on: session descriptor: (Dictionary newFrom: {
		'frameId' -> 1. 'index' -> 1. 'class' -> 'Object'. 'selector' -> 'yourself' }).
	session markEnded.
	self assert: context frameValues isEmpty.
	self assert: context sourceCode isNil.
	self assert: context receiver isNil.
	self assert: calls isEmpty
]

{ #category : 'tests' }
PRCRemoteDebugLifecycleTest >> testFailedCloseRetainsCleanupOwnership [

	session terminate.
	session clear.
	self assert: session isLive.
	self assert: cleanup size equals: 1.
	failCalls := false.
	peerLive := false.
	session retryTermination.
	self deny: session isLive.
	self assert: cleanup isEmpty.
	self assert: calls last equals: 'Debug.sessionStatus'
]

{ #category : 'tests' }
PRCRemoteDebugLifecycleTest >> testFrameReadDuringConnectionLossHasLocalFallback [
	| context |

	context := PRCRemoteContext on: session descriptor: (Dictionary newFrom: {
		'frameId' -> 1. 'index' -> 1. 'class' -> 'Object'. 'selector' -> 'yourself' }).
	running := false.
	self assert: context frameValues isEmpty.
	self deny: session isLive.
	self assert: calls asArray equals: #('Debug.sessionFrame')
]

{ #category : 'tests' }
PRCRemoteDebugLifecycleTest >> testInvalidStatusDoesNotLoseOwnership [

	session terminate.
	failCalls := false.
	peerLive := nil.
	session retryTermination.
	self assert: session isLive.
	self assert: cleanup size equals: 1
]

{ #category : 'tests' }
PRCRemoteDebugLifecycleTest >> testProceedTimeoutIsNotReportedAsSuccess [

	self should: [ session proceed ] raise: PRCCallTimeout.
	self assert: session isLive.
	self assert: calls asArray equals: #('Debug.sessionProceed')
]

{ #category : 'tests' }
PRCRemoteDebugLifecycleTest >> testReadTimeoutDoesNotEndLiveSession [

	self should: [ session frames ] raise: PRCCallTimeout.
	self assert: session isLive.
	self assert: calls asArray equals: #('Debug.sessionStack')
]

{ #category : 'tests' }
PRCRemoteDebugLifecycleTest >> testRetryTerminatesStillLivePeer [

	session terminate.
	failCalls := false.
	session retryTermination.
	self deny: session isLive.
	self deny: peerLive.
	self assert: cleanup isEmpty
]
