"
Specialized SUnit TestResult that intercepts a case exception while its signaler context is still live. PRCDebugService registers a callback to publish and pause that context, then normal SUnit handling continues when the stop is released or times out.
"
Class {
	#name : 'PRCDebugTestResult',
	#superclass : 'TestResult',
	#instVars : [
		'onCaseException'
	],
	#category : 'PulsarRemoteRPC-Server',
	#package : 'PulsarRemoteRPC-Server'
}

{ #category : 'accessing' }
PRCDebugTestResult >> onCaseException: aBlock [
	onCaseException := aBlock
]

{ #category : 'running' }
PRCDebugTestResult >> runCase: aTestCase [
	[ [
		aTestCase announce: TestCaseStarted withResult: self;
			runCaseManaged.
		self addPass: aTestCase ]
		on: self class failure , self class skip , self class warning , self class error
		do: [ :exception |
			((exception isKindOf: TestFailure) or: [ exception isKindOf: Error ])
				ifTrue: [ onCaseException ifNotNil: [ onCaseException value: exception value: aTestCase ] ].
			exception sunitAnnounce: aTestCase toResult: self ] ]
		ensure: [ aTestCase announce: TestCaseEnded withResult: self ]
]
