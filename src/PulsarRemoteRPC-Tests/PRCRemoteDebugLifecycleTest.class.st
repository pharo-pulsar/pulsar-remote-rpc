"
A socket-free connection double verifies that read timeouts preserve live sessions, failed termination retains a cleanup owner and peer status safely resolves ambiguous termination.
"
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
PRCRemoteDebugLifecycleTest >> isRunning [

	^ running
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
PRCRemoteDebugLifecycleTest >> testConnectionLossEndsLocalSession [

	running := false.
	self should: [ session frames ] raise: PRCConnectionClosed.
	self deny: session isLive.
	self assert: cleanup isEmpty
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
