"
Focused integration checks for timed RPC, raw pending waits, catalogs and debugger reads in the actual GTK GIL callback. No debugger windows are opened.
"
Class {
	#name : 'PRCGilWaitTest',
	#superclass : 'TestCase',
	#instVars : [
		'server',
		'client'
	],
	#category : 'PulsarRemoteRPC-Tests',
	#package : 'PulsarRemoteRPC-Tests'
}

{ #category : 'running' }
PRCGilWaitTest >> setUp [

	super setUp.
	server := PRCServer new.
	server dispatcher register: 'gilEcho' do: [ :value | value ].
	server startOnPort: 0.
	client := PRCConnection connectTo: '127.0.0.1' port: server port dispatcher: PRCDispatcher new.
	client autoDebugFailures: false.
	client prefetchEnabled: false
]

{ #category : 'running' }
PRCGilWaitTest >> tearDown [

	client ifNotNil: [ client close ].
	server ifNotNil: [ server stop ].
	super tearDown
]

{ #category : 'tests' }
PRCGilWaitTest >> testColdCatalogFromGtk [
	| includesPrint |

	includesPrint := self withGtk: [
		| facade |
		facade := client environment at: #Object.
		facade prcInvalidateCatalog.
		facade selectors includes: #printString ].
	self assert: includesPrint
]

{ #category : 'tests' }
PRCGilWaitTest >> testDebuggerColdReadsAndRefreshFromGtk [
	| started done remoteSession caller failure frameCount source |

	remoteSession := nil.
	failure := nil.
	source := nil.
	started := Semaphore new.
	done := Semaphore new.
	server dispatcher register: 'gilDebugBoom' do: [ :ignored | 1 / 0 ].
	client onDebugStarted: [ :session | remoteSession := session. started signal ].
	caller := [
		[ client call: 'gilDebugBoom' with: nil timeoutMilliseconds: 20 debug: true ]
			on: Error do: [ :e | failure := e ].
		done signal
	] forkAt: Processor userBackgroundPriority.
	[
		self deny: (started waitTimeoutMilliseconds: 2000).
		frameCount := self withGtk: [
			| frames model |
			model := PRCRemoteDebuggerModel newEnvironment: PvEnvironmentModel onSystem entity: remoteSession.
			self deny: model stack isEmpty.
			frames := remoteSession frames.
			source := frames last sourceCode.
			remoteSession refreshFrames.
			remoteSession frames size ].
		self assert: frameCount > 0.
		self assert: source notNil.
		self assert: remoteSession isLive.
		self assert: (done waitTimeoutMilliseconds: 50).
		self withGtk: [ remoteSession terminate ].
		self deny: (done waitTimeoutMilliseconds: 2000).
		self assert: failure code equals: 'DebugTerminated'.
		self assert: server sessions first debugSessions isEmpty.
		self assert: client pendingCount equals: 0
	] ensure: [
		remoteSession ifNotNil: [ remoteSession terminate ].
		caller isTerminated ifFalse: [ caller terminate ] ]
]

{ #category : 'tests' }
PRCGilWaitTest >> testDebuggerStepAndProceedFromGtk [
	| started done remoteSession caller failure |

	remoteSession := nil.
	failure := nil.
	started := Semaphore new.
	done := Semaphore new.
	server dispatcher register: 'gilDebugStep' do: [ :ignored | 1 / 0 ].
	client onDebugStarted: [ :session | remoteSession := session. started signal ].
	caller := [
		[ client call: 'gilDebugStep' with: nil timeoutMilliseconds: 20 debug: true ]
			on: Error do: [ :e | failure := e ].
		done signal
	] forkAt: Processor userBackgroundPriority.
	[
		self deny: (started waitTimeoutMilliseconds: 2000).
		self withGtk: [
			| frames |
			frames := remoteSession frames.
			self deny: frames isEmpty.
			remoteSession stepOver: frames first.
			"Stepping a signal frame may reach the request boundary; reload may be empty."
			remoteSession frames ].
		self assert: remoteSession isLive description: 'Step ended the session'.
		self withGtk: [ remoteSession proceed ].
		self deny: (done waitTimeoutMilliseconds: 2000).
		self assert: failure code equals: 'HandlerError'.
		self deny: remoteSession isLive.
		self assert: server sessions first debugSessions isEmpty
	] ensure: [
		remoteSession ifNotNil: [ remoteSession terminate ].
		caller isTerminated ifFalse: [ caller terminate ] ]
]

{ #category : 'tests' }
PRCGilWaitTest >> testFastTimedCallFromGtk [

	self assert: (self withGtk: [
		client call: 'gilEcho' with: 42 timeoutMilliseconds: 1000 ]) equals: 42.
	self assert: client pendingCount equals: 0.
	self assert: client timeoutScheduler size equals: 0
]

{ #category : 'tests' }
PRCGilWaitTest >> testRawPendingWaitFromGtk [

	self assert: (self withGtk: [
		(client request: 'gilEcho' with: 42) waitForMilliseconds: 1000 ]) equals: 42.
	self assert: client timeoutScheduler size equals: 0
]

{ #category : 'tests' }
PRCGilWaitTest >> testRealTimeoutFromGtk [
	| gate measurement |

	gate := Semaphore new.
	server dispatcher register: 'gilBlocked' do: [ :ignored | gate wait. true ].
	[
		measurement := self withGtk: [
			| start timedOut |
			start := Time millisecondClockValue.
			timedOut := false.
			[ client call: 'gilBlocked' with: nil timeoutMilliseconds: 40 ]
				on: PRCCallTimeout do: [ :e | timedOut := true ].
			{ timedOut. Time millisecondsSince: start } ].
		self assert: measurement first.
		self assert: measurement second >= 30.
		self assert: measurement second < 2000.
		self assert: client pendingCount equals: 0.
		self assert: client timeoutScheduler size equals: 0
	] ensure: [ gate signal ]
]

{ #category : 'private' }
PRCGilWaitTest >> withGtk: aBlock [
	"Capture failures inside the callback, not in GtkRunLoop's exception-forking boundary."
	| done worker result failure onGil timedOut |

	GRunLoop current ifNil: [ self skip ].
	done := Semaphore new.
	result := nil.
	failure := nil.
	onGil := false.
	worker := [
		[ GRunLoop defer: [
			[
				onGil := GRunLoop current naturalRunner isInGILWorkerContext.
				result := aBlock value
			] on: Exception do: [ :e | failure := e ] ] ]
			ensure: [ done signal ]
	] forkAt: Processor userBackgroundPriority.
	timedOut := done waitTimeoutMilliseconds: 5000.
	timedOut ifTrue: [
		worker terminate.
		self fail: 'GTK RPC check exceeded its off-GIL watchdog' ].
	self assert: onGil description: 'The test did not execute on the GIL worker'.
	failure ifNotNil: [ failure signal ].
	^ result
]
