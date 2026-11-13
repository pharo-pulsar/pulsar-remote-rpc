Class {
	#name : 'PRCDebugNotifierStub',
	#superclass : 'TestCase',
	#instVars : [
		'message'
	],
	#category : 'PulsarRemoteRPC-Tests',
	#package : 'PulsarRemoteRPC-Tests'
}

{ #category : 'test' }
PRCDebugNotifierStub >> foo [ ^ 1
]

{ #category : 'accessing' }
PRCDebugNotifierStub >> message [
	^ message
]

{ #category : 'notifying' }
PRCDebugNotifierStub >> notify: aString at: anIndex in: aText [
	message := aString.
	^ self
]
