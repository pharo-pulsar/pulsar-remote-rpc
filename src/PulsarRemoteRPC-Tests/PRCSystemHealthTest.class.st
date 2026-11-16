"
The health report of this image's RPC state, and the promise it exists to check: a session
that closes takes its own loops and caches down with it.

The counts here are about this image as a whole, so every test compares against what it
found before it opened a session rather than against an absolute number.
"
Class {
	#name : 'PRCSystemHealthTest',
	#superclass : 'TestCase',
	#instVars : [
		'server',
		'client'
	],
	#category : 'PulsarRemoteRPC-Tests',
	#package : 'PulsarRemoteRPC-Tests'
}

{ #category : 'opening' }
PRCSystemHealthTest >> openClient [
	"A connected session with the usual test settings. Both ends of a session count as
	 live: the client connection here and the session the server accepted."

	| newClient |
	newClient := PRCConnection connectTo: '127.0.0.1' port: server port dispatcher: PRCDispatcher new.
	newClient autoDebugFailures: false.
	newClient prefetchEnabled: false.
	^ newClient
]

{ #category : 'initialization' }
PRCSystemHealthTest >> setUp [

	super setUp.
	server := PRCServer new.
	server dispatcher register: 'echo' do: [ :value | value ].
	server startOnPort: 0
]

{ #category : 'initialization' }
PRCSystemHealthTest >> tearDown [

	server ifNotNil: [ server stop ].
	server := nil.
	client := nil.
	super tearDown
]

{ #category : 'processes' }
PRCSystemHealthTest >> testAClosedSessionIsNotRetainedByAnythingItStarted [
	"The reachability version of the same promise. I hold the session, the session the
	 server accepted for it, and their dispatcher only weakly, so if anything of the
	 session is still running - or if the session still holds the close callback the
	 server installed - the weak slots stay filled and this fails."

	| weak clientSession serverSession |
	clientSession := self openClient.
	clientSession call: 'echo' with: 'x' timeoutMilliseconds: 3000.
	serverSession := server sessions first.
	weak := WeakArray new: 3.
	weak at: 1 put: clientSession.
	weak at: 2 put: serverSession.
	weak at: 3 put: (clientSession instVarNamed: #dispatcher).
	clientSession close.
	server stop.
	"A test that still points at the session it closed cannot show that the session is
	 collectible, so let go of every handle before collecting."
	clientSession := nil.
	serverSession := nil.
	server := nil.
	Smalltalk garbageCollect.
	self assert: (weak at: 1) isNil description: 'the client session was kept alive'.
	self assert: (weak at: 2) isNil description: 'the session the server accepted was kept alive'.
	self assert: (weak at: 3) isNil description: 'the dispatcher under the closed session was kept alive'
]

{ #category : 'processes' }
PRCSystemHealthTest >> testLoopsStartedForASessionAreGoneOnceThatSessionIsClosed [
	"Each end of a session runs a reader, a maintenance loop and scheduler workers.
	 None of them can be left parked on a socket that has gone away, because a live
	 process is a garbage-collection root: it keeps its session, the dispatcher under
	 it and every class catalog that session cached. This is the count that quietly
	 grows when close does not end its own loops."

	| before |
	before := PRCSystemHealth report at: 'prcLoopProcesses'.
	client := self openClient.
	client call: 'echo' with: 'x' timeoutMilliseconds: 3000.
	self assert: (PRCSystemHealth report at: 'prcLoopProcesses') > before.
	client close.
	server stop.
	server := nil.
	client := nil.
	self assert: (PRCSystemHealth report at: 'prcLoopProcesses') <= before
]

{ #category : 'sessions' }
PRCSystemHealthTest >> testTheReportCountsTheSessionsThatAreOpenNow [
	"The report counts both ends of a session: the connection I opened and the one the
	 server accepted for it. Closing the pair has to bring the count back to where it was."

	| before |
	before := PRCSystemHealth report at: 'liveSessions'.
	client := self openClient.
	[ self assert: (PRCSystemHealth report at: 'liveSessions') - before equals: 2 ] ensure: [
			[ client ifNotNil: [ client close ] ]
				on: Error
				do: [ :error | nil ].
			server stop.
			server := nil ].
	self assert: (PRCSystemHealth report at: 'liveSessions') - before equals: 0
]
