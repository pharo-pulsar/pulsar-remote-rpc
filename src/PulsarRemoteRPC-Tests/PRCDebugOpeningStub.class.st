Class {
	#name : 'PRCDebugOpeningStub',
	#superclass : 'TestCase',
	#instVars : [
		'opened'
	],
	#category : 'PulsarRemoteRPC-Tests',
	#package : 'PulsarRemoteRPC-Tests'
}

{ #category : 'accessing' }
PRCDebugOpeningStub >> openDebugger [
	opened := true.
	^ self
]

{ #category : 'accessing' }
PRCDebugOpeningStub >> opened [
	^ opened == true
]
