"
Verifies broadcast catalog completion, load generations, stale-signal avoidance and loader interruption using local completion cells only.
"
Class {
	#name : 'PRCCatalogWaitTest',
	#superclass : 'TestCase',
	#instVars : [
		'scheduler',
		'facade',
		'processes'
	],
	#category : 'PulsarRemoteRPC-Tests',
	#package : 'PulsarRemoteRPC-Tests'
}

{ #category : 'private' }
PRCCatalogWaitTest >> fork: aBlock [
	| worker |

	worker := aBlock forkAt: Processor userBackgroundPriority.
	processes add: worker.
	^ worker
]

{ #category : 'running' }
PRCCatalogWaitTest >> setUp [

	super setUp.
	scheduler := PRCTimeoutScheduler new.
	scheduler start.
	processes := OrderedCollection new.
	facade := PRCCatalogWaitFixture
		on: self
		reference: (PRCReference session: 'catalog' owner: 'peer' id: 1
			metadata: (Dictionary newFrom: { 'className' -> 'CatalogFixture' }))
]

{ #category : 'running' }
PRCCatalogWaitTest >> tearDown [

	processes do: [ :each | each isTerminated ifFalse: [ each terminate ] ].
	scheduler stop.
	super tearDown
]

{ #category : 'tests' }
PRCCatalogWaitTest >> testAllFollowersReceiveOneFetch [
	| entered gate done result values |

	entered := Semaphore new.
	gate := Semaphore new.
	done := Semaphore new.
	values := Array new: 4.
	result := Dictionary newFrom: { 'name' -> 'loaded' }.
	facade prcFetchBlock: [ entered signal. gate wait. result ].
	self fork: [ values at: 1 put: facade prcLoadCatalog. done signal ].
	[
		self deny: (entered waitTimeoutMilliseconds: 2000).
		2 to: 4 do: [ :index |
			self fork: [ values at: index put: facade prcLoadCatalog. done signal ] ].
		self waitForFollowers: 3.
		gate signal.
		4 timesRepeat: [ self deny: (done waitTimeoutMilliseconds: 2000) ].
		values do: [ :each | self assert: each identicalTo: result ].
		self assert: facade prcWaiterCount equals: 0
	] ensure: [ gate signal ]
]

{ #category : 'tests' }
PRCCatalogWaitTest >> testConsecutiveLoadsHaveNoStaleSignal [
	| entered gate done result values |

	facade prcFetchBlock: [ Dictionary new ].
	facade prcLoadCatalog.
	facade prcInvalidateCatalog.
	entered := Semaphore new.
	gate := Semaphore new.
	done := Semaphore new.
	values := Array new: 2.
	result := Dictionary newFrom: { 'name' -> 'second' }.
	facade prcFetchBlock: [ entered signal. gate wait. result ].
	self fork: [ values at: 1 put: facade prcLoadCatalog. done signal ].
	[
		self deny: (entered waitTimeoutMilliseconds: 2000).
		self fork: [ values at: 2 put: facade prcLoadCatalog. done signal ].
		self waitForFollowers: 1.
		self assert: (done waitTimeoutMilliseconds: 30).
		gate signal.
		2 timesRepeat: [ self deny: (done waitTimeoutMilliseconds: 2000) ].
		values do: [ :each | self assert: each identicalTo: result ]
	] ensure: [ gate signal ]
]

{ #category : 'tests' }
PRCCatalogWaitTest >> testFollowerTimeoutDoesNotCancelLoader [
	| entered gate done loaderDone observed result |

	entered := Semaphore new.
	gate := Semaphore new.
	done := Semaphore new.
	loaderDone := Semaphore new.
	result := Dictionary newFrom: { 'name' -> 'late' }.
	facade prcFetchBlock: [ entered signal. gate wait. result ].
	self fork: [ facade prcLoadCatalog. loaderDone signal ].
	[
		self deny: (entered waitTimeoutMilliseconds: 2000).
		self fork: [ observed := facade prcLoadCatalog. done signal ].
		self deny: (done waitTimeoutMilliseconds: 2000).
		self assert: (observed at: 'selectors') isEmpty.
		self assert: (loaderDone waitTimeoutMilliseconds: 20).
		self assert: facade prcWaiterCount equals: 0.
		gate signal.
		self deny: (loaderDone waitTimeoutMilliseconds: 2000).
		self assert: facade prcLoadCatalog identicalTo: result
	] ensure: [ gate signal ]
]

{ #category : 'tests' }
PRCCatalogWaitTest >> testInterruptedLoaderReleasesFollowers [
	| entered gate done loader observed |

	entered := Semaphore new.
	gate := Semaphore new.
	done := Semaphore new.
	facade prcFetchBlock: [ entered signal. gate wait. Dictionary new ].
	loader := self fork: [ facade prcLoadCatalog ].
	self deny: (entered waitTimeoutMilliseconds: 2000).
	self fork: [ observed := facade prcLoadCatalog. done signal ].
	self waitForFollowers: 1.
	loader terminate.
	self deny: (done waitTimeoutMilliseconds: 2000).
	self assert: observed notNil.
	self assert: (observed at: 'selectors') isEmpty.
	self assert: facade prcWaiterCount equals: 0
]

{ #category : 'tests' }
PRCCatalogWaitTest >> testInvalidationRejectsObsoleteFetch [
	| entered gate done oldResult newResult observed |

	entered := Semaphore new.
	gate := Semaphore new.
	done := Semaphore new.
	oldResult := Dictionary newFrom: { 'name' -> 'old' }.
	newResult := Dictionary newFrom: { 'name' -> 'new' }.
	facade prcFetchBlock: [ entered signal. gate wait. oldResult ].
	self fork: [ observed := facade prcLoadCatalog. done signal ].
	[
		self deny: (entered waitTimeoutMilliseconds: 2000).
		facade prcInvalidateCatalog.
		facade prcFetchBlock: [ newResult ].
		self assert: facade prcLoadCatalog identicalTo: newResult.
		gate signal.
		self deny: (done waitTimeoutMilliseconds: 2000).
		self assert: observed identicalTo: newResult.
		self assert: facade prcLoadCatalog identicalTo: newResult
	] ensure: [ gate signal ]
]

{ #category : 'testing' }
PRCCatalogWaitTest >> timeoutScheduler [

	^ scheduler
]

{ #category : 'private' }
PRCCatalogWaitTest >> waitForFollowers: anInteger [
	| start |

	start := Time millisecondClockValue.
	[ facade prcWaiterCount = anInteger ] whileFalse: [
		(Time millisecondsSince: start) > 2000 ifTrue: [ self fail: 'Catalog followers did not subscribe' ].
		(Delay forMilliseconds: 5) wait ]
]
