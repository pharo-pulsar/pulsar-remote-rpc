"
Bound incoming work per connection. Interactive and bulk requests have separate workers and queues; nested callbacks use a bounded fast-admission lane and fail immediately when that lane is full. No worker waits behind another worker that is waiting for a callback.

Target image, before accepting clients:
    server handlersInteractive: 4 bulk: 1 queued: 64 nested: 8.

Client image:
    remote call: 'slowOperation' with: nil
        timeoutMilliseconds: 30000 lane: 'bulk'.

The scheduler is internal to PRCConnection. A timeout or explicit cancel removes queued work; running handlers are allowed to finish and their answers are suppressed. Each worker clears its last job before waiting again so callbacks are not retained accidentally. Stopping me wakes the workers and waits, within a bound, for the idle ones to actually leave their loop.
"
Class {
	#name : 'PRCRequestScheduler',
	#superclass : 'Object',
	#instVars : [
		'connection',
		'lock',
		'interactiveQueue',
		'bulkQueue',
		'interactiveWakeup',
		'bulkWakeup',
		'interactiveLimit',
		'bulkLimit',
		'queueLimit',
		'nestedLimit',
		'interactiveWorkers',
		'bulkWorkers',
		'running',
		'activeInteractive',
		'activeBulk',
		'activeNested',
		'activeJobs',
		'processDepths',
		'rejected',
		'canceled',
		'completed',
		'highWater'
	],
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'instance creation' }
PRCRequestScheduler class >> on: aConnection [
	^ self new initializeOn: aConnection
]

{ #category : 'cancellation' }
PRCRequestScheduler >> cancel: identifier [
	"Remove a queued request or mark a running request to suppress its reply.
	 This cannot safely interrupt arbitrary application code already executing."

	^ lock critical: [
		| found |
		found := false.
		{ interactiveQueue. bulkQueue } do: [ :queue |
			| job |
			job := queue detect: [ :each | each matchesCancellation: identifier ] ifNone: [ nil ].
			job ifNotNil: [ queue remove: job. found := true ] ].
		(activeJobs includesKey: identifier) ifTrue: [
			activeJobs at: identifier put: true.
			found := true ].
		found ifTrue: [ canceled := canceled + 1 ].
		found ]

]

{ #category : 'diagnostics' }
PRCRequestScheduler >> diagnostics [
	"Snapshot current occupancy, limits and cumulative counts under one lock.
	 A running RPC.diagnostics handler itself appears in activeInteractive."
	^ lock critical: [ Dictionary newFrom: {
		'queuedInteractive' -> interactiveQueue size.
		'queuedBulk' -> bulkQueue size.
		'activeInteractive' -> activeInteractive.
		'activeBulk' -> activeBulk.
		'activeNested' -> activeNested.
		'interactiveLimit' -> interactiveLimit.
		'bulkLimit' -> bulkLimit.
		'queueLimit' -> queueLimit.
		'nestedLimit' -> nestedLimit.
		'highWater' -> highWater.
		'rejected' -> rejected.
		'canceled' -> canceled.
		'completed' -> completed } ]
]

{ #category : 'private' }
PRCRequestScheduler >> execute: job lane: lane [
	"Associate the current process with its incoming depth so outgoing calls
	 carry their callback chain. Release the process mapping and active slot
	 even if handler execution fails."

	| process identifier |
	process := Processor activeProcess.
	identifier := job trackedCallIdentifier.
	lock critical: [ processDepths at: process put: job depth + 1 ].
	[ connection processScheduled: job ] ensure: [
		lock critical: [
			processDepths removeKey: process ifAbsent: [ ].
			identifier ifNotNil: [ activeJobs removeKey: identifier ifAbsent: [ ] ].
			lane = 'nested' ifTrue: [ activeNested := activeNested - 1 ].
			lane = 'interactive' ifTrue: [ activeInteractive := activeInteractive - 1 ].
			lane = 'bulk' ifTrue: [ activeBulk := activeBulk - 1 ].
			completed := completed + 1 ] ]

]

{ #category : 'initialization' }
PRCRequestScheduler >> initializeOn: aConnection [
	connection := aConnection.
	lock := Mutex new.
	interactiveQueue := OrderedCollection new.
	bulkQueue := OrderedCollection new.
	interactiveWakeup := Semaphore new.
	bulkWakeup := Semaphore new.
	interactiveLimit := 4.
	bulkLimit := 1.
	queueLimit := 64.
	nestedLimit := 8.
	interactiveWorkers := OrderedCollection new.
	bulkWorkers := OrderedCollection new.
	activeInteractive := 0.
	activeBulk := 0.
	activeNested := 0.
	activeJobs := Dictionary new.
	processDepths := IdentityDictionary new.
	rejected := 0.
	canceled := 0.
	completed := 0.
	highWater := 0.
	running := false.
	^ self
]

{ #category : 'configuration' }
PRCRequestScheduler >> interactive: interactive bulk: bulk queued: queued nested: nested [
	({ interactive. bulk. queued. nested } allSatisfy: [ :each |
		each isInteger and: [ each between: 1 and: 128 ] ])
		ifFalse: [ PRCConfigurationError signal: 'Invalid RPC handler limits' ].
	lock critical: [
		running ifTrue: [ PRCConfigurationError signal: 'Configure handler limits before starting the session' ].
		interactiveLimit := interactive.
		bulkLimit := bulk.
		queueLimit := queued.
		nestedLimit := nested ]
]

{ #category : 'cancellation' }
PRCRequestScheduler >> isCancelled: identifier [
	^ lock critical: [ activeJobs at: identifier ifAbsent: [ false ] ]
]

{ #category : 'scheduling' }
PRCRequestScheduler >> outgoingDepth [
	^ lock critical: [ processDepths at: Processor activeProcess ifAbsent: [ 0 ] ]
]

{ #category : 'cancellation' }
PRCRequestScheduler >> registerActiveIdentifier: identifier [
	activeJobs at: identifier put: false

]

{ #category : 'lifecycle' }
PRCRequestScheduler >> start [
	"Create only the configured number of ordinary workers. Nested requests
	 fork on admission, with an independent bound, to preserve callback progress."
	lock critical: [ running := true ].
	1 to: interactiveLimit do: [ :index |
		interactiveWorkers add: (
			[ 
				self 
					workFrom: interactiveQueue 
					wakeup: interactiveWakeup
					lane: 'interactive' 
			] 
			forkAt: Processor userBackgroundPriority
			named: 'PRCRequestScheduler-interactiveWorker: ', index printString) ].
	1 to: bulkLimit do: [ :index |
		bulkWorkers add: (
			[ 
				self 
					workFrom: bulkQueue 
					wakeup: bulkWakeup 
					lane: 'bulk' 
			] 
			forkAt: Processor userBackgroundPriority
			named: 'PRCRequestScheduler-bulkWorker: ', index printString) ]
]

{ #category : 'controlling' }
PRCRequestScheduler >> stop [
	"Drop queued work and wake the workers so they leave their loop. A handler that is
	 already running is not forcibly ended: the closed connection makes its reply go
	 nowhere, and unwinding application code from underneath the RPC layer would be
	 worse than waiting for it. Waiting for the parked workers to actually leave is
	 what makes close observable rather than eventual - a woken worker that has not
	 been scheduled yet is still a live process, and a live process roots this
	 scheduler, and through it the session, its dispatcher and every catalog that
	 session cached."

	lock critical: [
			running := false.
			interactiveQueue removeAll.
			bulkQueue removeAll.
			activeJobs removeAll ].
	interactiveWorkers size timesRepeat: [ interactiveWakeup signal ].
	bulkWorkers size timesRepeat: [ bulkWakeup signal ].
	self waitForWorkersToLeave
]

{ #category : 'scheduling' }
PRCRequestScheduler >> submit: job [
	"Admit one decoded request or notification without blocking the reader.
	 Root work enters a bounded lane queue; nested work runs immediately when
	 capacity exists. Answer #queued, #nested, #overloaded, #depth or #closed.
	 A callback that cannot enter fails fast rather than deadlocking a pool."

	| result depth lane wakeup |
	depth := job depth.
	lane := job lane.
	result := lock critical: [
		running ifFalse: [ #closed ] ifTrue: [
			depth > nestedLimit ifTrue: [
				rejected := rejected + 1.
				#depth ] ifFalse: [
				depth > 0 ifTrue: [
					activeNested >= nestedLimit
						ifTrue: [ rejected := rejected + 1. #overloaded ]
						ifFalse: [
							activeNested := activeNested + 1.
							self trackActive: job.
							#nested ] ]
				ifFalse: [
					(interactiveQueue size + bulkQueue size) >= queueLimit
						ifTrue: [ rejected := rejected + 1. #overloaded ]
						ifFalse: [
							(lane = 'bulk' ifTrue: [ bulkQueue ] ifFalse: [ interactiveQueue ])
								addLast: job.
							highWater := highWater max: interactiveQueue size + bulkQueue size.
							#queued ] ] ] ] ].
	result = #nested ifTrue: [
		[ self execute: job lane: 'nested' ] forkAt: Processor userBackgroundPriority ].
	result = #queued ifTrue: [
		wakeup := lane = 'bulk' ifTrue: [ bulkWakeup ] ifFalse: [ interactiveWakeup ].
		wakeup signal ].
	^ result

]

{ #category : 'private' }
PRCRequestScheduler >> trackActive: job [
	"Only requests have a pending call whose reply can be suppressed."

	job trackActiveIn: self

]

{ #category : 'controlling' }
PRCRequestScheduler >> waitForWorkersToLeave [
	"Give every worker that is not the caller a bounded chance to be scheduled and
	 leave its loop. The wait has to actually block: a worker runs at background
	 priority, so yielding my own priority is not enough to let it run at all. A worker
	 that is inside an application handler is allowed to stay - close must not wait for
	 application code - which is why this is bounded."

	| attempts |
	attempts := 20.
	[ self workersStillRunning and: [ attempts > 0 ] ] whileTrue: [
			attempts := attempts - 1.
			(Delay forMilliseconds: 5) wait ]
]

{ #category : 'private' }
PRCRequestScheduler >> workFrom: queue wakeup: semaphore lane: lane [
	"Consume the selected lane's queue. Semaphore signals can outlive a queued
	 request removed by cancellation, so an empty wakeup is harmless. Clear job
	 after execution so an idle process does not root the last arguments."
	| job |
	[ lock critical: [ running ] ] whileTrue: [
		semaphore wait.
		job := lock critical: [
			queue isEmpty ifTrue: [ nil ] ifFalse: [
				| next |
				next := queue removeFirst.
				lane = 'bulk'
					ifTrue: [ activeBulk := activeBulk + 1 ]
					ifFalse: [ activeInteractive := activeInteractive + 1 ].
				self trackActive: next.
				next ] ].
		job ifNotNil: [
			self execute: job lane: lane.
			"An idle worker must not root its last request's arguments or callbacks."
			job := nil ] ]
]

{ #category : 'controlling' }
PRCRequestScheduler >> workersStillRunning [

	| current |
	current := Processor activeProcess.
	^ interactiveWorkers , bulkWorkers anySatisfy: [ :each |
			  [ each ~~ current and: [ each isTerminated not ] ]
				  on: Exception
				  do: [ :e | false ] ]
]
