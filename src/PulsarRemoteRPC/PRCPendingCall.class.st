"A single outstanding request. A semaphore makes synchronous waiting optional."
Class {
	#name : #PRCPendingCall,
	#superclass : #Object,
	#instVars : [ 'semaphore', 'completed', 'value', 'failure', 'lock', 'identifier' ],
	#category : #'PulsarRemoteRPC-Session',
	#package : #PulsarRemoteRPC
}

{ #category : #initialization }
PRCPendingCall >> initialize [
	super initialize.
	semaphore := Semaphore new.
	lock := Mutex new.
	completed := false
]

{ #category : #accessing }
PRCPendingCall >> identifier [
	^ identifier
]

{ #category : #accessing }
PRCPendingCall >> identifier: anInteger [
	identifier := anInteger
]

{ #category : #completion }
PRCPendingCall >> completeWith: aValue [
	lock critical: [
		completed ifFalse: [
			value := aValue.
			completed := true.
			semaphore signal ] ]
]

{ #category : #completion }
PRCPendingCall >> failWith: aMessage [
	lock critical: [
		completed ifFalse: [
			failure := aMessage.
			completed := true.
			semaphore signal ] ]
]

{ #category : #waiting }
PRCPendingCall >> waitForMilliseconds: milliseconds [
	semaphore waitTimeoutMilliseconds: milliseconds.
	^ lock critical: [
		completed ifFalse: [ self error: 'RPC timeout' ].
		failure ifNotNil: [ self error: failure ].
		value ]
]
