"
SUnit TestResult subclass used by PRCTestService to report each completed case. runCase: preserves normal SUnit execution and calls the installed progress block after the case finishes, so clients can receive incremental Tests.progress notifications.
"
Class {
	#name : 'PRCProgressTestResult',
	#superclass : 'TestResult',
	#instVars : [
		'onCaseFinished'
	],
	#category : 'PulsarRemoteRPC-Server',
	#package : 'PulsarRemoteRPC-Server'
}

{ #category : 'accessing' }
PRCProgressTestResult >> onCaseFinished: aBlock [
	onCaseFinished := aBlock
]

{ #category : 'running' }
PRCProgressTestResult >> runCase: aTestCase [
	super runCase: aTestCase.
	onCaseFinished ifNotNil: [ onCaseFinished value: aTestCase value: self ]
]
