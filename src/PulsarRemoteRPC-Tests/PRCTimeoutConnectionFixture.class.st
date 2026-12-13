"
A connection state machine without a socket, dispatcher or reader. Used only to test pending-call ownership and queued cancellation races.
"
Class {
	#name : 'PRCTimeoutConnectionFixture',
	#superclass : 'PRCConnection',
	#category : 'PulsarRemoteRPC-Tests',
	#package : 'PulsarRemoteRPC-Tests'
}

{ #category : 'testing' }
PRCTimeoutConnectionFixture >> cancellationIds [

	^ stateLock critical: [ pendingCancellations asArray ]
]

{ #category : 'closing' }
PRCTimeoutConnectionFixture >> close [
	| outstanding |

	outstanding := stateLock critical: [
		| previous |
		running := false.
		previous := pending values asArray.
		pending removeAll.
		previous ].
	outstanding do: [ :each | each failWith: (PRCConnectionClosed new messageText: 'closed test connection') ].
	timeoutScheduler stop
]

{ #category : 'initialization' }
PRCTimeoutConnectionFixture >> initialize [

	super initialize.
	stateLock := Mutex new.
	pending := Dictionary new.
	pendingCancellations := OrderedCollection new.
	debugCleanup := OrderedCollection new.
	maintenanceWakeup := Semaphore new.
	running := true.
	timeoutScheduler := PRCTimeoutScheduler new.
	timeoutScheduler start
]

{ #category : 'testing' }
PRCTimeoutConnectionFixture >> newPending: anIdentifier [
	| call |

	call := PRCPendingCall new.
	call identifier: anIdentifier.
	call connection: self.
	stateLock critical: [ pending at: anIdentifier put: call ].
	^ call
]
