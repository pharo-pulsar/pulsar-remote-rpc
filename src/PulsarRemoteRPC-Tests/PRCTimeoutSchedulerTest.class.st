"
Exercises deadline ownership, cancellation, completion races, clock rollover and shutdown without opening sockets or GTK windows.
"
Class {
	#name : 'PRCTimeoutSchedulerTest',
	#superclass : 'TestCase',
	#instVars : [
		'scheduler'
	],
	#category : 'PulsarRemoteRPC-Tests',
	#package : 'PulsarRemoteRPC-Tests'
}

{ #category : 'running' }
PRCTimeoutSchedulerTest >> setUp [

	super setUp.
	scheduler := PRCTimeoutScheduler new
]

{ #category : 'running' }
PRCTimeoutSchedulerTest >> tearDown [

	scheduler stop.
	super tearDown
]

{ #category : 'tests' }
PRCTimeoutSchedulerTest >> testClockRollover [
	| now call |

	now := SmallInteger maxVal - 20.
	scheduler clock: [ now ].
	scheduler start.
	call := PRCPendingCall new.
	scheduler register: call milliseconds: 30.
	now := 10.
	scheduler expireDue.
	self should: [ call wait ] raise: PRCCallTimeout
]

{ #category : 'tests' }
PRCTimeoutSchedulerTest >> testCompletionBeforeRegistration [
	| call |

	scheduler start.
	call := PRCPendingCall new.
	call completeWith: 42.
	self assert: (scheduler register: call milliseconds: 100) isNil.
	self assert: scheduler size equals: 0.
	self assert: call wait equals: 42
]

{ #category : 'tests' }
PRCTimeoutSchedulerTest >> testCompletionRetiresDeadline [
	| call |

	scheduler start.
	call := PRCPendingCall new.
	scheduler register: call milliseconds: 10000.
	call completeWith: 42.
	self assert: scheduler size equals: 0.
	self assert: call wait equals: 42
]

{ #category : 'tests' }
PRCTimeoutSchedulerTest >> testEarlierRegistrationWakesWorker [
	| later earlier start |

	scheduler start.
	later := PRCPendingCall new.
	earlier := PRCPendingCall new.
	scheduler register: later milliseconds: 5000.
	start := Time millisecondClockValue.
	self should: [ earlier waitForMilliseconds: 30 on: scheduler ] raise: PRCCallTimeout.
	self assert: (Time millisecondsSince: start) >= 20.
	self assert: (Time millisecondsSince: start) < 2000.
	self deny: later isCompleted.
	later completeWith: 42
]

{ #category : 'tests' }
PRCTimeoutSchedulerTest >> testExpiryOrderAndEqualDeadlines [
	| now first second later |

	now := 100.
	scheduler clock: [ now ].
	scheduler start.
	first := PRCPendingCall new.
	second := PRCPendingCall new.
	later := PRCPendingCall new.
	scheduler register: later milliseconds: 100.
	scheduler register: first milliseconds: 20.
	scheduler register: second milliseconds: 20.
	now := 120.
	scheduler expireDue.
	self should: [ first wait ] raise: PRCCallTimeout.
	self should: [ second wait ] raise: PRCCallTimeout.
	self deny: later isCompleted.
	self assert: scheduler size equals: 1.
	later completeWith: 42
]

{ #category : 'tests' }
PRCTimeoutSchedulerTest >> testInvalidTimeoutDoesNotRegister [
	| call |

	scheduler start.
	call := PRCPendingCall new.
	self should: [ call waitForMilliseconds: 'bad' on: scheduler ] raise: PRCInvalidParametersError.
	self assert: scheduler size equals: 0
]

{ #category : 'tests' }
PRCTimeoutSchedulerTest >> testNegativeTimeoutExpiresImmediately [
	| call |

	scheduler start.
	call := PRCPendingCall new.
	self should: [ call waitForMilliseconds: -1 on: scheduler ] raise: PRCCallTimeout.
	self assert: scheduler size equals: 0
]

{ #category : 'tests' }
PRCTimeoutSchedulerTest >> testStopFailsAndReleasesWaiters [
	| call |

	scheduler start.
	call := PRCPendingCall new.
	scheduler register: call milliseconds: 10000.
	scheduler stop.
	self should: [ call wait ] raise: PRCConnectionClosed.
	self assert: scheduler size equals: 0.
	self deny: scheduler isRunning.
	scheduler stop
]

{ #category : 'tests' }
PRCTimeoutSchedulerTest >> testUnregisteredTokenCannotExpireCall [
	| now call token |

	now := 100.
	scheduler clock: [ now ].
	scheduler start.
	call := PRCPendingCall new.
	token := scheduler register: call milliseconds: 20.
	scheduler unregister: token.
	now := 200.
	scheduler expireDue.
	self deny: call isCompleted.
	self assert: scheduler size equals: 0
]
