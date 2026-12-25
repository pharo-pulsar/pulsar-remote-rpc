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
		'autoDebug',
		'connection',
		'deadlineScheduler',
		'releaseOnDebugStart'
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
	| changed |

	changed := lock critical: [
		completed
			ifTrue: [ false ]
			ifFalse: [
				value := aValue.
				completed := true.
				true ] ].
	changed ifTrue: [
		self retireDeadline.
		connection := nil.
		deadlineScheduler := nil.
		semaphore signal ]
]

{ #category : 'accessing' }
PRCPendingCall >> connection: aConnection [

	connection := aConnection
]

{ #category : 'completion' }
PRCPendingCall >> deadlineExpired [
	"Only the connection may claim an outstanding remote call. Local waiters own themselves."
	| owner |

	owner := connection.
	owner
		ifNil: [ self failWith: (PRCCallTimeout new messageText: 'RPC timeout') ]
		ifNotNil: [ owner expirePending: self ]
]

{ #category : 'accessing' }
PRCPendingCall >> deadlineScheduler: aScheduler [

	deadlineScheduler := aScheduler
]

{ #category : 'accessing' }
PRCPendingCall >> debug: aBoolean [
	debug := aBoolean == true
]

{ #category : 'completion' }
PRCPendingCall >> failWith: anException [
	| changed |

	changed := lock critical: [
		completed
			ifTrue: [ false ]
			ifFalse: [
				failure := anException.
				completed := true.
				true ] ].
	changed ifTrue: [
		self retireDeadline.
		connection := nil.
		deadlineScheduler := nil.
		semaphore signal ]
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

{ #category : 'testing' }
PRCPendingCall >> isCompleted [

	^ lock critical: [ completed ]
]

{ #category : 'accessing' }
PRCPendingCall >> isDebug [
	"Answer whether this call asked the peer for a live debug session."
	^ debug == true
]

{ #category : 'completion' }
PRCPendingCall >> prepareDeadlineOn: aScheduler [
	"Bind the queue while holding the completion lock, without nesting queue acquisition."

	^ lock critical: [
		completed
			ifTrue: [ false ]
			ifFalse: [
				deadlineScheduler := aScheduler.
				true ] ]
]

{ #category : 'testing' }
PRCPendingCall >> releaseOnDebugStart [

	^ releaseOnDebugStart == true
]

{ #category : 'accessing' }
PRCPendingCall >> releaseOnDebugStart: aBoolean [

	releaseOnDebugStart := aBoolean == true
]

{ #category : 'completion' }
PRCPendingCall >> retireDeadline [

	deadlineScheduler ifNotNil: [ :owner | owner unregisterCall: self ]
]

{ #category : 'waiting' }
PRCPendingCall >> wait [
	"Only an ordinary semaphore wait runs on the caller, including a GTK callback."

	^ [
		semaphore wait.
		lock critical: [
			completed ifFalse: [ PRCCallInterrupted signal: 'RPC call was interrupted' ].
			failure ifNotNil: [ failure signal ].
			value ] ] ensure: [
		connection ifNotNil: [ :owner | owner abandonPending: self ] ]
]

{ #category : 'waiting' }
PRCPendingCall >> waitForMilliseconds: milliseconds [
	| owner |

	milliseconds isInteger
		ifFalse: [ PRCInvalidParametersError signal: 'RPC timeout must be an integer number of milliseconds' ].
	owner := connection.
	owner ifNil: [
		self isCompleted ifTrue: [ ^ self wait ].
		PRCConfigurationError signal: 'A timed RPC call needs its owning connection' ].
	^ self waitForMilliseconds: milliseconds on: owner timeoutScheduler
]

{ #category : 'waiting' }
PRCPendingCall >> waitForMilliseconds: milliseconds on: aScheduler [
	"Register before a plain semaphore wait, including when called from GTK."
	| token |

	^ [
		token := aScheduler register: self milliseconds: milliseconds.
		self wait ] ensure: [
		aScheduler unregister: token.
		deadlineScheduler := nil.
		connection ifNotNil: [ :owner | owner abandonPending: self ] ]
]
