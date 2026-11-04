"Capture a SUnit failure while its signaling context is still live."
Class {
	#name : #PRCDebugTestResult,
	#superclass : #TestResult,
	#instVars : [ 'onCaseException' ],
	#category : #'PulsarRemoteRPC-Debug',
	#package : #PulsarRemoteRPC
}

{ #category : #accessing }
PRCDebugTestResult >> onCaseException: aBlock [
	onCaseException := aBlock
]

{ #category : #running }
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
