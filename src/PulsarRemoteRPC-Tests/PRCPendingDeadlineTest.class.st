"
Verifies that reply, cancellation, timeout, interruption and close claim each pending entry at most once without exercising network or UI code.
"
Class {
	#name : 'PRCPendingDeadlineTest',
	#superclass : 'TestCase',
	#instVars : [
		'connection'
	],
	#category : 'PulsarRemoteRPC-Tests',
	#package : 'PulsarRemoteRPC-Tests'
}

{ #category : 'running' }
PRCPendingDeadlineTest >> setUp [

	super setUp.
	connection := PRCTimeoutConnectionFixture new
]

{ #category : 'running' }
PRCPendingDeadlineTest >> tearDown [

	connection close.
	super tearDown
]

{ #category : 'tests' }
PRCPendingDeadlineTest >> testCloseWinsBeforeTimedRegistration [
	| call |

	call := connection newPending: 1.
	connection close.
	self should: [ call waitForMilliseconds: 1000 ] raise: PRCConnectionClosed.
	self assert: connection timeoutScheduler size equals: 0.
	self assert: connection cancellationIds isEmpty
]

{ #category : 'tests' }
PRCPendingDeadlineTest >> testCompletedCallReleasesItsOwner [
	| call |

	call := connection newPending: 1.
	connection forgetPending: 1.
	call completeWith: 42.
	self assert: ((PRCPendingCall slotNamed: #connection) read: call) isNil.
	self assert: ((PRCPendingCall slotNamed: #deadlineScheduler) read: call) isNil.
	self assert: (call waitForMilliseconds: 1000) equals: 42
]

{ #category : 'tests' }
PRCPendingDeadlineTest >> testConcurrentReplyAndExpiryHaveOneWinner [
	| call done outcome |

	1 to: 25 do: [ :identifier |
		call := connection newPending: identifier.
		done := Semaphore new.
		[ connection expirePending: call. done signal ] forkAt: Processor userBackgroundPriority.
		[
			(connection forgetPending: identifier) ifNotNil: [ :claimed | claimed completeWith: 42 ].
			done signal
		] forkAt: Processor userBackgroundPriority.
		2 timesRepeat: [ self deny: (done waitTimeoutMilliseconds: 2000) ].
		outcome := [ call wait ] on: PRCCallTimeout do: [ :e | #timeout ].
		self assert: (outcome = 42 or: [ outcome = #timeout ]).
		self assert: connection pendingCount equals: 0 ]
]

{ #category : 'tests' }
PRCPendingDeadlineTest >> testExplicitCancellationBeatsTimeout [
	| call code |

	call := connection newPending: 1.
	self assert: (connection cancelRequest: call).
	self deny: (connection expirePending: call).
	code := [ call wait ] on: PRCRemoteError do: [ :e | e code ].
	self assert: code equals: 'Canceled'.
	self assert: connection cancellationIds equals: #(1)
]

{ #category : 'tests' }
PRCPendingDeadlineTest >> testInterruptedWaitReleasesPendingState [
	| call worker start |

	call := connection newPending: 1.
	worker := [ call waitForMilliseconds: 10000 ] forkAt: Processor userBackgroundPriority.
	[
		start := Time millisecondClockValue.
		[ connection timeoutScheduler size = 1 ] whileFalse: [
			(Time millisecondsSince: start) > 2000 ifTrue: [ self fail: 'Timed wait did not register' ].
			(Delay forMilliseconds: 5) wait ].
		worker terminate.
		self assert: connection pendingCount equals: 0.
		self assert: connection timeoutScheduler size equals: 0.
		self assert: connection cancellationIds equals: #(1).
		self assert: call isCompleted
	] ensure: [ worker isTerminated ifFalse: [ worker terminate ] ]
]

{ #category : 'tests' }
PRCPendingDeadlineTest >> testReplyClaimBeatsTimeout [
	| call |

	call := connection newPending: 1.
	connection timeoutScheduler register: call milliseconds: 10000.
	self assert: (connection forgetPending: 1) identicalTo: call.
	self deny: (connection expirePending: call).
	call completeWith: 42.
	self assert: call wait equals: 42.
	self assert: connection cancellationIds isEmpty.
	self assert: connection timeoutScheduler size equals: 0
]

{ #category : 'tests' }
PRCPendingDeadlineTest >> testTimeoutClaimsEntryAndQueuesOneCancellation [
	| call |

	call := connection newPending: 1.
	self assert: (connection expirePending: call).
	self deny: (connection expirePending: call).
	call completeWith: 42.
	self should: [ call wait ] raise: PRCCallTimeout.
	self assert: connection pendingCount equals: 0.
	self assert: connection cancellationIds equals: #(1)
]
