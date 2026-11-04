"A SUnit result that reports each finished test without changing suite execution."
Class {
	#name : #PRCProgressTestResult,
	#superclass : #TestResult,
	#instVars : [ 'onCaseFinished' ],
	#category : #'PulsarRemoteRPC-Tests',
	#package : #PulsarRemoteRPC
}

{ #category : #accessing }
PRCProgressTestResult >> onCaseFinished: aBlock [
	onCaseFinished := aBlock
]

{ #category : #running }
PRCProgressTestResult >> runCase: aTestCase [
	super runCase: aTestCase.
	onCaseFinished ifNotNil: [ onCaseFinished value: aTestCase value: self ]
]
