"The local completion cell for one request ID. A waiter blocks on a semaphore until a response, failure, timeout, or connection close. PRCConnection removes timed-out calls from pending; a late reply is still decoded to observe and eventually drop any foreign references in its result."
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
	"Wait for a response or failure up to the specified timeout. On timeout signal an RPC timeout; PRCConnection removes the pending entry, but does not cancel remote execution."
	semaphore waitTimeoutMilliseconds: milliseconds.
	^ lock critical: [
		completed ifFalse: [ self error: 'RPC timeout' ].
		failure ifNotNil: [ self error: failure ].
		value ]
]
