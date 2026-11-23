"
The local completion cell for one request ID. A waiter blocks on a semaphore until a response, failure, timeout, or connection close. PRCConnection removes timed-out calls from pending; a late reply is still decoded to observe and eventually drop any foreign references in its result.
"
Class {
	#name : 'PRCPendingCall',
	#superclass : 'Object',
	#instVars : [
		'semaphore',
		'completed',
		'value',
		'failure',
		'lock',
		'identifier',
		'description',
		'debug',
		'autoDebug'
	],
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'accessing' }
PRCPendingCall >> autoDebug [
	"Answer whether this call was marked debuggable automatically by the connection."
	^ autoDebug == true
]

{ #category : 'accessing' }
PRCPendingCall >> autoDebug: aBoolean [
	autoDebug := aBoolean == true
]

{ #category : 'completion' }
PRCPendingCall >> completeWith: aValue [
	lock critical: [
		completed ifFalse: [
			value := aValue.
			completed := true.
			semaphore signal ] ]
]

{ #category : 'accessing' }
PRCPendingCall >> debug: aBoolean [
	debug := aBoolean == true
]

{ #category : 'completion' }
PRCPendingCall >> failWith: anException [
	"Complete this call with a failure. The payload is always an exception: the
	 error that stopped a send, or a PRCRemoteError for a request this connection
	 aborted (Canceled, ConnectionClosed) or that the peer answered. The waiters
	 signal it, so the caller sees the failure as it was raised."

	lock critical: [
			completed ifFalse: [
					failure := anException.
					completed := true.
					semaphore signal ] ]
]

{ #category : 'accessing' }
PRCPendingCall >> identifier [
	^ identifier
]

{ #category : 'accessing' }
PRCPendingCall >> identifier: anInteger [
	identifier := anInteger
]

{ #category : 'initialization' }
PRCPendingCall >> initialize [
	super initialize.
	semaphore := Semaphore new.
	lock := Mutex new.
	completed := false.
	debug := false.
	autoDebug := false
]

{ #category : 'accessing' }
PRCPendingCall >> isDebug [
	"Answer whether this call asked the peer for a live debug session."
	^ debug == true
]

{ #category : 'waiting' }
PRCPendingCall >> wait [
	"Wait for a response or failure without a deadline. Debuggable calls stay pending while the peer keeps a live debug session suspended."

	semaphore wait.
	^ lock critical: [
			  completed ifFalse: [ PRCCallInterrupted signal: 'RPC call was interrupted' ].
			  failure ifNotNil: [ failure signal ].
			  value ]
]

{ #category : 'waiting' }
PRCPendingCall >> waitForMilliseconds: milliseconds [
	"Wait for a response or failure up to the specified timeout. PRCConnection
	 removes a timed-out pending call and cancels queued work at the peer;
	 an already running handler is not interrupted."

	semaphore waitTimeoutMilliseconds: milliseconds.
	^ lock critical: [
			  completed ifFalse: [ PRCCallTimeout signal: 'RPC timeout' ].
			  failure ifNotNil: [ failure signal ].
			  value ]
]
