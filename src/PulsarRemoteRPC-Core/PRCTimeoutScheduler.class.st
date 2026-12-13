"
Owns one interruptible deadline process for a connection. Timed callers wait on ordinary semaphores; this worker expires pending calls without performing network I/O. Deadlines use accumulated rollover-safe millisecond ticks and are removed eagerly when calls finish.
"
Class {
	#name : 'PRCTimeoutScheduler',
	#superclass : 'Object',
	#instVars : [
		'lock',
		'entries',
		'wakeup',
		'process',
		'running',
		'clock',
		'lastTick',
		'elapsed'
	],
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'testing' }
PRCTimeoutScheduler >> clock: aBlock [
	"Install a test clock before starting the deadline process."

	lock critical: [
		running ifTrue: [ PRCConfigurationError signal: 'Cannot replace a running timeout clock' ].
		clock := aBlock.
		lastTick := nil.
		elapsed := 0 ]
]

{ #category : 'private' }
PRCTimeoutScheduler >> expireDue [
	"Keep due entries owned until delivery so stop cannot strand a local waiter."
	| due now |

	due := lock critical: [
		| expired index |
		now := self nowMilliseconds.
		expired := OrderedCollection new.
		index := 1.
		[ index <= entries size and: [ (entries at: index) key <= now ] ]
			whileTrue: [
				expired add: (entries at: index) value.
				index := index + 1 ].
		expired asArray ].
	due do: [ :each |
		each deadlineExpired.
		self unregisterCall: each ]
]

{ #category : 'initialization' }
PRCTimeoutScheduler >> initialize [

	super initialize.
	lock := Mutex new.
	entries := SortedCollection sortBlock: [ :earlier :later | earlier key <= later key ].
	wakeup := Semaphore new.
	running := false.
	clock := [ Time millisecondClockValue ].
	elapsed := 0
]

{ #category : 'testing' }
PRCTimeoutScheduler >> isRunning [

	^ lock critical: [ running ]
]

{ #category : 'private' }
PRCTimeoutScheduler >> millisecondsUntilNextDeadline [

	^ lock critical: [
		entries isEmpty
			ifTrue: [ 1000 ]
			ifFalse: [ ((entries first key - self nowMilliseconds) max: 0) min: 1000 ] ]
]

{ #category : 'private' }
PRCTimeoutScheduler >> nowMilliseconds [
	"Called under lock; accumulate elapsed ticks across primitive clock rollover."
	| tick |

	tick := clock value.
	lastTick ifNotNil: [ elapsed := elapsed + (Time milliseconds: tick since: lastTick) ].
	lastTick := tick.
	^ elapsed
]

{ #category : 'scheduling' }
PRCTimeoutScheduler >> register: pendingCall milliseconds: milliseconds [
	| token |

	milliseconds isInteger
		ifFalse: [ PRCInvalidParametersError signal: 'RPC timeout must be an integer number of milliseconds' ].
	token := lock critical: [
		pendingCall isCompleted ifTrue: [ ^ nil ].
		running ifFalse: [ PRCConnectionClosed signal: 'RPC timeout scheduler is stopped' ].
		(pendingCall prepareDeadlineOn: self) ifFalse: [ ^ nil ].
		token := (self nowMilliseconds + (milliseconds max: 0)) -> pendingCall.
		entries add: token.
		token ].
	wakeup signal.
	^ token
]

{ #category : 'accessing' }
PRCTimeoutScheduler >> size [

	^ lock critical: [ entries size ]
]

{ #category : 'controlling' }
PRCTimeoutScheduler >> start [

	lock critical: [
		running ifTrue: [ ^ self ].
		self nowMilliseconds.
		running := true.
		process := [ self timeoutLoop ]
			forkAt: Processor userBackgroundPriority + 1
			named: 'PRC timeouts' ]
]

{ #category : 'controlling' }
PRCTimeoutScheduler >> stop [
	| worker outstanding |

	worker := lock critical: [
		| previous |
		running := false.
		outstanding := entries asArray collect: [ :each | each value ].
		entries removeAll.
		previous := process.
		process := nil.
		previous ].
	outstanding do: [ :each |
		each failWith: (PRCConnectionClosed new messageText: 'RPC timeout scheduler stopped') ].
	wakeup signal.
	(worker notNil and: [ worker ~~ Processor activeProcess ])
		ifTrue: [ worker terminate ]
]

{ #category : 'private' }
PRCTimeoutScheduler >> timeoutLoop [

	[ self isRunning ] whileTrue: [
		self expireDue.
		wakeup waitTimeoutMilliseconds: self millisecondsUntilNextDeadline ]
]

{ #category : 'scheduling' }
PRCTimeoutScheduler >> unregister: aToken [

	aToken ifNil: [ ^ self ].
	lock critical: [ entries remove: aToken ifAbsent: [ ] ].
	wakeup signal
]

{ #category : 'scheduling' }
PRCTimeoutScheduler >> unregisterCall: aCall [

	lock critical: [ entries removeAllSuchThat: [ :each | each value == aCall ] ].
	wakeup signal
]
