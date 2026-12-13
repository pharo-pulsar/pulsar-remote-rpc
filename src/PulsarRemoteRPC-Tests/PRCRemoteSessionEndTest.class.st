"
Tests the exactly-once end announcement and subscriber lifecycle of client-side remote debug sessions.
"
Class {
	#name : 'PRCRemoteSessionEndTest',
	#superclass : 'TestCase',
	#instVars : [
		'events'
	],
	#category : 'PulsarRemoteRPC-Tests',
	#package : 'PulsarRemoteRPC-Tests'
}

{ #category : 'helpers' }
PRCRemoteSessionEndTest >> newSession [

	^ PRCRemoteDebugSession
		on: (Dictionary newFrom: { 'sessionId' -> 'end-test'. 'requestId' -> 1 })
		connection: nil
]

{ #category : 'events' }
PRCRemoteSessionEndTest >> recordEnd: anAnnouncement [

	events add: anAnnouncement
]

{ #category : 'running' }
PRCRemoteSessionEndTest >> setUp [

	super setUp.
	events := OrderedCollection new.
]

{ #category : 'tests' }
PRCRemoteSessionEndTest >> testConcurrentEndAnnouncesOnce [
	| session gate done processes |

	session := self newSession.
	session when: PRCRemoteDebugSessionEnded send: #recordEnd: to: self.
	gate := Semaphore new.
	done := Semaphore new.
	processes := (1 to: 12) collect: [ :index |
		[ gate wait. [ session markEnded ] ensure: [ done signal ] ] fork ].
	[
		12 timesRepeat: [ gate signal ].
		12 timesRepeat: [ self deny: (done waitTimeoutMilliseconds: 2000) ].
		self assert: events size equals: 1
	] ensure: [
		processes do: [ :each | each isTerminated ifFalse: [ each terminate ] ] ]
]

{ #category : 'tests' }
PRCRemoteSessionEndTest >> testEndAnnouncesOnceAndClearDoesNotTerminate [
	| session |

	session := self newSession.
	session when: PRCRemoteDebugSessionEnded send: #recordEnd: to: self.
	session markEnded; markEnded; clear.
	self deny: session isLive.
	self assert: session frames isEmpty.
	self assert: events size equals: 1.
	self assert: events first session identicalTo: session
]

{ #category : 'tests' }
PRCRemoteSessionEndTest >> testEndedSessionDoesNotOpenADebugger [
	| session |

	session := self newSession.
	session markEnded.
	self assert: session openDebugger isNil
]

{ #category : 'tests' }
PRCRemoteSessionEndTest >> testFetchCompletingAfterEndDoesNotRepublishFrames [
	| session |

	session := PRCRemoteSessionEndFetchFixture
		on: (Dictionary newFrom: { 'sessionId' -> 'fetch-end'. 'requestId' -> 1 })
		connection: nil.
	self assert: session frames isEmpty.
	self deny: session isLive.
	self assert: session frames isEmpty
]

{ #category : 'tests' }
PRCRemoteSessionEndTest >> testUnsubscribeReleasesTheListener [
	| session |

	session := self newSession.
	session when: PRCRemoteDebugSessionEnded send: #recordEnd: to: self.
	session unsubscribe: self.
	session markEnded.
	self assert: events isEmpty
]
