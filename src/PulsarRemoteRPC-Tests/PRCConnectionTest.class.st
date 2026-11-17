"
Loopback integration tests for session handshake, bidirectional requests, error and timeout handling, optional browsing/editing/test/debug services, and connection cleanup. Each test owns and closes its server and client.
"
Class {
	#name : 'PRCConnectionTest',
	#superclass : 'TestCase',
	#instVars : [
		'server',
		'client',
		'clientDispatcher'
	],
	#category : 'PulsarRemoteRPC-Tests',
	#package : 'PulsarRemoteRPC-Tests'
}

{ #category : 'tests' }
PRCConnectionTest >> assertQueueOverloadFor: peer session: session first: first second: second third: third gate: gate [
	| rejected code |
	rejected := peer request: 'blocked' with: 4.
	code := [ rejected waitForMilliseconds: 3000 ]
		on: PRCRemoteError do: [ :error | error code ].
	self assert: code equals: 'Overloaded'.
	self assert: (session diagnostics at: 'rejected') equals: 1.
	self assert: (peer cancelRequest: second).
	self assert: (peer cancelRequest: third).
	self should: [ second waitForMilliseconds: 1000 ] raise: Error.
	gate signal.
	self assert: (first waitForMilliseconds: 3000) equals: 1.
	1 to: 100 do: [ :ignored |
		(session diagnostics at: 'canceled') >= 2 ifTrue: [
			self assert: (session diagnostics at: 'queuedInteractive') equals: 0.
			^ self ].
		(Delay forMilliseconds: 10) wait ].
	self fail: 'Queued cancellation did not reach the peer'
]

{ #category : 'tests - remote dictionary' }
PRCConnectionTest >> dictionaryProxyFor: aDictionary named: aString [
	"Register a fresh export for aString and answer the paging proxy the client builds for a dictionary."
	server dispatcher register: aString withSessionDo: [ :ignored :session |
		session export: aDictionary ].
	^ client proxyFor: ( client call: aString with: nil timeoutMilliseconds: 3000 )
]

{ #category : 'running' }
PRCConnectionTest >> setUp [
	super setUp.
	server := PRCServer new.
	server dispatcher register: 'echo' do: [ :value | value ].
	server startOnPort: 0.
	clientDispatcher := PRCDispatcher new.
	client := PRCConnection connectTo: '127.0.0.1' port: server port dispatcher: clientDispatcher.
	client autoDebugFailures: false
]

{ #category : 'running' }
PRCConnectionTest >> tearDown [
	client ifNotNil: [ client close ].
	server ifNotNil: [ server stop ].
	super tearDown
]

{ #category : 'tests' }
PRCConnectionTest >> testApplicationFramesUseTheNegotiatedSoilCodec [
	"The default preferences put Soil first, so the fixture pair must have
	negotiated it already and an echo round-trips through Soil framing."

	| value result |
	self assert: ( ( client instVarNamed: #frame ) codec class ) equals: PRCSoilCodec.
	value := Dictionary newFrom: {
		('name' -> 'élève').
		('blob' -> #[ 0 1 255 ]).
		('symbol' -> #pinned).
		('items' -> #( 1 2 3 )) }.
	result := client call: 'echo' with: value timeoutMilliseconds: 3000.
	self assert: result equals: value
]

{ #category : 'tests' }
PRCConnectionTest >> testApplicationFramesUseTheNegotiatedStonCodec [
	"STON only wins when an endpoint pins it ahead of the default Soil; the
	pair then carries every application frame in STON framing."

	| stonServer stonClient value result |
	stonServer := PRCServer new.
	stonServer dispatcher register: 'ston-echo' do: [ :each | each ].
	stonServer startOnPort: 0.
	PRCConnection wireCodecPreferences: #( 'ston' 'msgpack' ).
	[
		stonClient := PRCConnection
			connectTo: '127.0.0.1'
			port: stonServer port
			dispatcher: PRCDispatcher new.
		self assert: ( ( stonClient instVarNamed: #frame ) codec class ) equals: PRCStonCodec.
		value := Dictionary newFrom: {
			('name' -> 'élève').
			('blob' -> #[ 0 1 255 ]).
			('symbol' -> #pinned).
			('items' -> #( 1 2 3 )) }.
		result := stonClient call: 'ston-echo' with: value timeoutMilliseconds: 3000.
		self assert: result equals: value ] ensure: [
		stonClient ifNotNil: [ :each | each close ].
		stonServer stop.
		PRCConnection initialize ]
]

{ #category : 'tests' }
PRCConnectionTest >> testBulkHandlerDoesNotBlockInteractiveCall [
	| entered gate bulk start elapsed |
	entered := Semaphore new.
	gate := Semaphore new.
	server dispatcher register: 'slowBulk' do: [ :ignored |
		entered signal.
		gate wait.
		true ].
	bulk := client request: 'slowBulk' with: nil lane: 'bulk'.
	[ self deny: (entered waitTimeoutMilliseconds: 3000).
		start := Time millisecondClockValue.
		self assert: (client call: 'echo' with: 42 timeoutMilliseconds: 1000) equals: 42.
		elapsed := Time milliseconds: Time millisecondClockValue since: start.
		self assert: elapsed < 1000.
		self assert: ((server sessions first diagnostics) at: 'activeBulk') equals: 1 ]
		ensure: [ gate signal ].
	self assert: (bulk waitForMilliseconds: 3000)
]

{ #category : 'tests' }
PRCConnectionTest >> testCallbackCanReenterWithOnlyOneInteractiveWorker [
	| limited peer callbacks |
	limited := PRCServer new.
	limited handlersInteractive: 1 bulk: 1 queued: 2 nested: 2.
	limited dispatcher register: 'outer' withSessionDo: [ :number :session |
		session call: 'callback' with: number timeoutMilliseconds: 3000 ].
	limited dispatcher register: 'inner' do: [ :number | number + 1 ].
	limited startOnPort: 0.
	callbacks := PRCDispatcher new.
	peer := PRCConnection connectTo: '127.0.0.1' port: limited port
		dispatcher: callbacks.
	[ callbacks register: 'callback' do: [ :number |
		peer call: 'inner' with: number timeoutMilliseconds: 3000 ].
		self assert: (peer call: 'outer' with: 41 timeoutMilliseconds: 3000)
			equals: 42.
		self assert: ((limited sessions first diagnostics) at: 'activeNested')
			equals: 0 ]
		ensure: [ peer close. limited stop ]
]

{ #category : 'Protocol (tests) - 52 selector(s)' }
PRCConnectionTest >> testClassCatalogSnapshotAndExplicitResolution [

	| classes catalog owner names page reference classProxy |
	classes := {
		           String.
		           Object }.
	catalog := PRCClassCatalogService new.
	catalog classesBlock: [ classes ].
	catalog installOn: server dispatcher.
	owner := server sessions first.
	reference := client call: 'Classes.open' with: nil timeoutMilliseconds: 3000.
	self assert: owner exportedCount equals: 1.
	names := client collectionFor: reference.
	classes := {
		           Array.
		           Object }.
	page := names prcPageFrom: 1 count: 128.
	self assert: (page at: 'items') equals: #( 'Object' 'String' ).
	self assert: (page at: 'done').
	self assert: owner exportedCount equals: 1.
	self should: [ client call: 'Classes.resolve' with: 'String' timeoutMilliseconds: 3000 ] raise: Error.
	self should: [ client call: 'Classes.resolve' with: 42 timeoutMilliseconds: 3000 ] raise: Error.
	classProxy := client proxyFor: (client call: 'Classes.resolve' with: 'Object' timeoutMilliseconds: 3000).
	self assert: owner exportedCount equals: 2.
	self assert: (client invoke: classProxy selector: #name arguments: #(  )) equals: #Object.
	self assert: names prcRelease.
	self assert: owner exportedCount equals: 1.
	self should: [ names prcPageFrom: 1 count: 1 ] raise: Error.
	self assert: (client invoke: classProxy selector: #name arguments: #(  )) equals: #Object.
	self assert: (client release: classProxy timeoutMilliseconds: 3000).
	self assert: owner exportedCount equals: 0.
	self assert: (client call: 'echo' with: 8 timeoutMilliseconds: 3000) equals: 8
]

{ #category : 'Protocol (tests) - 49 selector(s)' }
PRCConnectionTest >> testClassCatalogSnapshotExpiresWithoutClosingSession [
	| now owner names |
	PRCClassCatalogService installOn: server dispatcher.
	owner := server sessions first.
	now := 1000.
	owner leaseClock: [ now ].
	owner leaseMilliseconds: 100.
	names := client collectionFor:
		(client call: 'Classes.open' with: nil timeoutMilliseconds: 3000).
	self assert: owner exportedCount equals: 1.
	now := 1100.
	self assert: owner sweepExpiredExports equals: 1.
	self should: [ names prcPageFrom: 1 count: 1 ] raise: Error.
	self assert: client isRunning.
	self assert: ((client call: 'Classes.resolve' with: 'Object' timeoutMilliseconds: 3000)
		isKindOf: PRCReference)
]

{ #category : 'tests' }
PRCConnectionTest >> testClassCommentReadAndValidation [
	| owner reference emptyReference previous |
	PRCClassCatalogService installOn: server dispatcher.
	owner := server sessions first.
	previous := PRCEditFixture comment.
	[ 
		PRCEditFixture comment: 'A remote fixture comment'.
		reference := client call: 'Classes.resolve' with: 'PRCEditFixture' timeoutMilliseconds: 3000.
		self assert: (client call: 'Classes.comment' with: reference timeoutMilliseconds: 3000)
			equals: 'A remote fixture comment'.
		self assert: owner exportedCount equals: 1.
		self should: [ client call: 'Classes.comment' with: 'PRCEditFixture' timeoutMilliseconds: 3000 ] raise: Error.
		self assert: (client release: reference timeoutMilliseconds: 3000).
		self assert: owner exportedCount equals: 0.
		Object comment ifNil: [
			emptyReference := client call: 'Classes.resolve' with: 'Object' timeoutMilliseconds: 3000.
			self assert: (client call: 'Classes.comment' with: emptyReference timeoutMilliseconds: 3000) isNil.
			self assert: (client release: emptyReference timeoutMilliseconds: 3000) ]
	] ensure: [ PRCEditFixture comment: previous ]
]

{ #category : 'Protocol (tests) - 43 selector(s)' }
PRCConnectionTest >> testClassDetailsCopiesMetadataWithoutNewReferences [
	| owner reference details root |
	PRCClassCatalogService installOn: server dispatcher.
	owner := server sessions first.
	reference := client call: 'Classes.resolve' with: 'PRCConnection' timeoutMilliseconds: 3000.
	self assert: owner exportedCount equals: 1.
	details := client call: 'Classes.details' with: reference timeoutMilliseconds: 3000.
	self assert: (details at: 'name') equals: 'PRCConnection'.
	self assert: (details at: 'superclass') equals: 'Object'.
	self assert: (details at: 'package') equals: 'PulsarRemoteRPC-Core'.
	self assert: ((details at: 'instanceVariables') includes: 'socket').
	self assert: (details at: 'classInstanceVariables') equals: ( PRCConnection class instVarNames collect: [ :name | name asString ] ).
	self assert: (details at: 'classVariables') equals: ( PRCConnection classVarNames collect: [ :name | name asString ] ).
	self assert: owner exportedCount equals: 1.
	self should: [ client call: 'Classes.details' with: 'PRCConnection' timeoutMilliseconds: 3000 ] raise: Error.
	self should: [ client call: 'Classes.details' with: nil timeoutMilliseconds: 3000 ] raise: Error.
	self assert: (client release: reference timeoutMilliseconds: 3000).
	self assert: owner exportedCount equals: 0.
	root := client call: 'Classes.resolve' with: 'ProtoObject' timeoutMilliseconds: 3000.
	self assert: ((client call: 'Classes.details' with: root timeoutMilliseconds: 3000) at: 'superclass') isNil.
	self assert: (client release: root timeoutMilliseconds: 3000)
]

{ #category : 'tests' }
PRCConnectionTest >> testClassEditsAndMethodEditsTravelOnSeparateStreams [
	"One producer per event, and a peer that subscribes to one stream does not pay for
	 the other: a comment edit reaches Classes.changed and a compile reaches
	 Methods.changed, each carrying only its own kind. Both streams are already
	 subscribed by the connection itself, so this installs nothing."

	| classEvents methodEvents classArrived methodArrived comment original protocol payload |
	classEvents := OrderedCollection new.
	methodEvents := OrderedCollection new.
	classArrived := Semaphore new.
	methodArrived := Semaphore new.
	clientDispatcher register: 'Classes.changed' do: [ :payload |
			classEvents add: payload.
			classArrived signal ].
	clientDispatcher register: 'Methods.changed' do: [ :payload |
			methodEvents add: payload.
			methodArrived signal ].
	comment := PRCEditFixture comment.
	original := (PRCEditFixture >> #value) sourceCode.
	protocol := (PRCEditFixture protocolOfSelector: #value) name.
	[
		PRCEditFixture comment: 'A comment used to prove the class stream works'.
		self deny: (classArrived waitTimeoutMilliseconds: 3000).
		payload := classEvents first.
		self assert: (payload at: 'kind') equals: 'class'.
		self assert: (payload at: 'change') equals: 'modified'.
		self assert: methodEvents isEmpty.
		PRCEditFixture compile: 'value ^ 11' classified: protocol.
		self deny: (methodArrived waitTimeoutMilliseconds: 3000).
		self assert: (methodEvents first at: 'kind') equals: 'method'.
		self assert: (methodEvents first at: 'selector') equals: 'value'.
		self assert: (classEvents select: [ :each | (each at: 'kind') = 'method' ]) isEmpty ] ensure: [
			PRCEditFixture comment: comment.
			PRCEditFixture compile: original classified: protocol ]
]

{ #category : 'tests' }
PRCConnectionTest >> testClientCollectionArgumentRunsTargetSideIteration [
	| fixture |
	fixture := (client environment at: #PRCObjectFixture) new.
	fixture stored: 'needle'.
	self assert: (fixture firstMatchIn: (Set with: 'hay' with: 'needle')) equals: 'needle'.
	self assert: (fixture firstMatchIn: (Array with: 'a' with: 'b')) isNil.
	fixture stored: 3.
	self assert: (fixture firstMatchIn: (OrderedCollection with: 1 with: 2 with: 3)) equals: 3.
	self assert: client exportedCount equals: 0
]

{ #category : 'tests' }
PRCConnectionTest >> testClosedSessionIsRemovedFromServer [
	self assert: (client call: 'echo' with: 1 timeoutMilliseconds: 3000) equals: 1.
	self assert: server sessions size equals: 1.
	client close.
	1 to: 20 do: [ :ignored |
		server sessions isEmpty ifTrue: [ ^ self ].
		(Delay forMilliseconds: 50) wait ].
	self assert: server sessions isEmpty
]

{ #category : 'tests' }
PRCConnectionTest >> testDebugSessionFromHeldFailureWalksStackAndResumes [
	"The session handle exposes the failure locator, frame descriptors walked
	over the frozen stack, and the park controls; resume ends the park."

	| error session |
	server dispatcher register: 'sessBoom' do: [ :ignored | self error: 'session failure' ].
	error := [ client call: 'sessBoom' with: nil timeoutMilliseconds: 3000 hold: 15000 ]
		         on: PRCRemoteError
		         do: [ :each | each ].
	session := error debugSession.
	self assert: session failureId equals: error failureId.
	self assert: session isHeld.
	self assert: session remoteError notNil.
	self assert: session stack size >= 2.
	self assert: ( session stack first at: 'selector' ) notNil.
	self assert: session resume.
	16 timesRepeat: [
		( server sessions first isHoldingFailure: error failureId ) ifFalse: [ ^ self ].
		(Delay forMilliseconds: 200) wait ].
	self fail: 'Park never ended after session resume'
]

{ #category : 'tests' }
PRCConnectionTest >> testDebugStartAndReleaseValidation [
	| service request |
	service := PRCDebugService installOn: server dispatcher.
	request := Dictionary newFrom: { 'class' -> 'PRCTestRunFixture'. 'selector' -> 'testMissing' }.
	self should: [ client call: 'Debug.startTest' with: request timeoutMilliseconds: 3000 ] raise: Error.
	request at: 'selector' put: 42.
	self should: [ client call: 'Debug.startTest' with: request timeoutMilliseconds: 3000 ] raise: Error.
	self should: [ client call: 'Debug.startTest' with: (Dictionary newFrom: {
		'class' -> 'Object'. 'selector' -> 'testAnything' }) timeoutMilliseconds: 3000 ] raise: Error.
	self should: [ client call: 'Debug.startTest' with: nil timeoutMilliseconds: 3000 ] raise: Error.
	self should: [ client call: 'Debug.release' with: 'missing' timeoutMilliseconds: 3000 ] raise: Error.
	self should: [ client call: 'Debug.release' with: 42 timeoutMilliseconds: 3000 ] raise: Error.
	self should: [ client call: 'Debug.stack' with: nil timeoutMilliseconds: 3000 ] raise: Error.
	self should: [ client call: 'Debug.stack' with: (Dictionary newFrom: {
		'stopId' -> 'missing'. 'start' -> 0. 'count' -> 1 })
		timeoutMilliseconds: 3000 ] raise: Error.
	self should: [ client call: 'Debug.stack' with: (Dictionary newFrom: {
		'stopId' -> 'missing'. 'start' -> 1. 'count' -> 0 })
		timeoutMilliseconds: 3000 ] raise: Error.
	self should: [ client call: 'Debug.stack' with: (Dictionary newFrom: {
		'stopId' -> 'missing'. 'start' -> 514. 'count' -> 1 })
		timeoutMilliseconds: 3000 ] raise: Error.
	self should: [ client call: 'Debug.stack' with: (Dictionary newFrom: {
		'stopId' -> 'missing'. 'start' -> 1. 'count' -> 1 })
		timeoutMilliseconds: 3000 ] raise: Error.
	self should: [ client call: 'Debug.frame' with: nil timeoutMilliseconds: 3000 ] raise: Error.
	self should: [ client call: 'Debug.frame' with: (Dictionary newFrom: {
		'stopId' -> 'missing'. 'index' -> 0 })
		timeoutMilliseconds: 3000 ] raise: Error.
	self should: [ client call: 'Debug.frame' with: (Dictionary newFrom: {
		'stopId' -> 'missing'. 'index' -> 513 })
		timeoutMilliseconds: 3000 ] raise: Error.
	self should: [ client call: 'Debug.frame' with: (Dictionary newFrom: {
		'stopId' -> 'missing'. 'index' -> 1 })
		timeoutMilliseconds: 3000 ] raise: Error.
	self assert: service activeCount equals: 0
]

{ #category : 'Protocol (tests) - 51 selector(s)' }
PRCConnectionTest >> testDirectSubclassSnapshotAndValidation [
	| classes catalog owner parent children empty |
	classes := { PRCEditFixture. PRCConnection. String. Object. ProtoObject }.
	catalog := PRCClassCatalogService new.
	catalog classesBlock: [ classes ].
	catalog installOn: server dispatcher.
	owner := server sessions first.
	parent := client call: 'Classes.resolve' with: 'Object' timeoutMilliseconds: 3000.
	children := client collectionFor:
		(client call: 'Classes.subclasses' with: parent timeoutMilliseconds: 3000).
	self assert: ((children prcPageFrom: 1 count: 128) at: 'items')
		equals: #('PRCConnection' 'PRCEditFixture').
	self assert: owner exportedCount equals: 2.
	classes := { PRCConnection. Object }.
	self assert: ((children prcPageFrom: 1 count: 128) at: 'items')
		equals: #('PRCConnection' 'PRCEditFixture').
	empty := client collectionFor:
		(client call: 'Classes.subclasses' with: parent timeoutMilliseconds: 3000).
	self assert: ((empty prcPageFrom: 1 count: 128) at: 'items') equals: #('PRCConnection').
	self should: [ client call: 'Classes.subclasses' with: 'Object' timeoutMilliseconds: 3000 ] raise: Error.
	self should: [ client call: 'Classes.subclasses' with: nil timeoutMilliseconds: 3000 ] raise: Error.
	children prcRelease.
	empty prcRelease.
	self assert: owner exportedCount equals: 1.
	self assert: (client release: parent timeoutMilliseconds: 3000).
	self assert: owner exportedCount equals: 0
]

{ #category : 'tests' }
PRCConnectionTest >> testEchoAndConcurrentRequests [
	| calls blob |
	blob := ByteArray new: 200000 withAll: 42.
	self assert: (client call: 'echo' with: blob timeoutMilliseconds: 3000) equals: blob.
	calls := (1 to: 32) collect: [ :index | client request: 'echo' with: { index. 'été' } ].
	calls withIndexDo: [ :call :index |
		self assert: (call waitForMilliseconds: 3000) equals: { index. 'été' } ].
	self assert: client pendingCount equals: 0
]

{ #category : 'tests' }
PRCConnectionTest >> testEncodingErrorsDoNotBreakConnection [
	server dispatcher register: 'unsupported' do: [ :ignored | Object new ].
	server dispatcher register: 'oversized' do: [ :ignored | ByteArray new: 1048576 withAll: 42 ].
	self should: [ client call: 'unsupported' with: nil timeoutMilliseconds: 3000 ] raise: Error.
	self should: [ client call: 'oversized' with: nil timeoutMilliseconds: 3000 ] raise: Error.
	self should: [ client request: 'echo' with: Object new ] raise: Error.
	self assert: (client call: 'echo' with: 123 timeoutMilliseconds: 3000) equals: 123
]

{ #category : 'tests' }
PRCConnectionTest >> testEverySessionOfAServerHearsOneCopyOfItsOwnChangeNotifications [
	"One announcement mirror per dispatcher serves every session of that dispatcher, so
	 a peer that connects second is not left out and neither peer is told twice. Before
	 the mirror belonged to the dispatcher a second connection either doubled the
	 traffic or replaced the first subscriber."

	| secondClient secondDispatcher secondEvents secondArrived firstEvents firstArrived original protocol |
	firstEvents := OrderedCollection new.
	secondEvents := OrderedCollection new.
	firstArrived := Semaphore new.
	secondArrived := Semaphore new.
	clientDispatcher register: 'Methods.changed' do: [ :payload |
			firstEvents add: payload.
			firstArrived signal ].
	secondDispatcher := PRCDispatcher new.
	secondClient := PRCConnection connectTo: '127.0.0.1' port: server port dispatcher: secondDispatcher.
	secondClient autoDebugFailures: false.
	secondDispatcher register: 'Methods.changed' do: [ :payload |
			secondEvents add: payload.
			secondArrived signal ].
	original := (PRCEditFixture >> #value) sourceCode.
	protocol := (PRCEditFixture protocolOfSelector: #value) name.
	[
		PRCEditFixture compile: 'value ^ 13' classified: protocol.
		self deny: (firstArrived waitTimeoutMilliseconds: 3000).
		self deny: (secondArrived waitTimeoutMilliseconds: 3000).
		self assert: (firstEvents select: [ :each | (each at: 'selector') = 'value' ]) size equals: 1.
		self assert: (secondEvents select: [ :each | (each at: 'selector') = 'value' ]) size equals: 1 ] ensure: [
			[ secondClient close ]
				on: Error
				do: [ :error | nil ].
			PRCEditFixture compile: original classified: protocol ]
]

{ #category : 'tests' }
PRCConnectionTest >> testExpiredOwnReferenceInResponseFailsOnlyThatCall [
	| now reference call |
	now := 1000.
	client leaseClock: [ now ].
	client leaseMilliseconds: 100.
	reference := client export: Object new.
	server dispatcher register: 'delayedEcho' do: [ :value |
		(Delay forMilliseconds: 100) wait.
		value ].
	call := client request: 'delayedEcho' with: reference.
	now := 1100.
	self should: [ call waitForMilliseconds: 3000 ] raise: Error.
	self assert: client isRunning.
	self assert: (client call: 'echo' with: 11 timeoutMilliseconds: 3000) equals: 11
]

{ #category : 'tests' }
PRCConnectionTest >> testExpiredReferenceCannotBeRenewedOrInvoked [

	| now object proxy owner |
	now := 1000.
	owner := server sessions first.
	owner leaseClock: [ now ].
	owner leaseMilliseconds: 100.
	object := Object new.
	server dispatcher register: 'model' withSessionDo: [ :ignored :session | session export: object ].
	proxy := client proxyFor: (client call: 'model' with: nil timeoutMilliseconds: 3000).
	now := 1100.
	self assert: owner sweepExpiredExports equals: 1.
	client renewTrackedReferences.
	self should: [ client invoke: proxy selector: #yourself arguments: #(  ) ] raise: Error.
	self assert: (client call: 'echo' with: 9 timeoutMilliseconds: 3000) equals: 9
]

{ #category : 'tests' }
PRCConnectionTest >> testExplicitReleaseRevokesAliasesWithoutClosingSession [

	| object reference proxy alias |
	object := OrderedCollection with: 1.
	server dispatcher register: 'model' withSessionDo: [ :ignored :session | session export: object ].
	reference := client call: 'model' with: nil timeoutMilliseconds: 3000.
	proxy := client proxyFor: reference.
	alias := client proxyFor: reference.
	self assert: (client release: proxy timeoutMilliseconds: 3000).
	self deny: (client release: proxy timeoutMilliseconds: 3000).
	self assert: server sessions first exportedCount equals: 0.
	self should: [ client invoke: proxy selector: #size arguments: #(  ) ] raise: Error.
	self should: [ client invoke: alias selector: #size arguments: #(  ) ] raise: Error.
	self deny: (client release: reference timeoutMilliseconds: 3000).
	client renewTrackedReferences.
	self assert: server sessions first exportedCount equals: 0.
	self assert: (client call: 'echo' with: 7 timeoutMilliseconds: 3000) equals: 7
]

{ #category : 'tests' }
PRCConnectionTest >> testExplicitRemoteSendsAndIdentity [

	| object reference proxy again |
	object := OrderedCollection with: 'one'.
	server dispatcher register: 'model' withSessionDo: [ :ignored :session | session export: object ].
	reference := client call: 'model' with: nil timeoutMilliseconds: 3000.
	proxy := client proxyFor: reference.
	self assert: (client invoke: proxy selector: #size arguments: #(  )) equals: 1.
	self assert: (client invoke: proxy selector: #add: arguments: { 'two' }) equals: 'two'.
	self assert: (client invoke: proxy selector: #at: arguments: { 2 }) equals: 'two'.
	again := client invoke: proxy selector: #yourself arguments: #(  ).
	self assert: again equals: proxy.
	self assert: server sessions first exportedCount equals: 1.
	self assert: (client invoke: proxy selector: #size arguments: #(  )) equals: 2.
	self assert: object size equals: 2
]

{ #category : 'ests\'' }
PRCConnectionTest >> testFailureContextSnapshotsAreBoundedToRecentFrames [  

	| error context frames |
	server dispatcher register: 'deepBoom' do: [ :ignored |
		| recurse |
		recurse := [ :n | n > 0 ifTrue: [ recurse value: n - 1 ] ifFalse: [ nil foo ] ].
		recurse value: 200 ].
	error := [ client call: 'deepBoom' with: nil timeoutMilliseconds: 10000 ]
		         on: PRCRemoteError
		         do: [ :each | each ].
	context := error remoteContext.
	self assert: context notNil.
	frames := OrderedCollection new.
	[ context notNil and: [ frames size < 100 ] ] whileTrue: [
		frames add: context.
		context := context sender ].
	self assert: frames size <= ( PRCConnection new failureContextDepthLimit + 1 ).
	self assert: frames size >= 2
]

{ #category : 'tests' }
PRCConnectionTest >> testFailureHeldNotificationDeliversLiveDebugSession [
	"The peer notifies Failure.held before answering the failure, so the
	observer receives a working session while the remote worker is parked,
	with the same locator the answer will carry."

	| delivered session error |
	delivered := Semaphore new.
	client onFailureHeld: [ :aSession | session := aSession. delivered signal ].
	server dispatcher register: 'notifyBoom' do: [ :ignored | self error: 'notify failure' ].
	error := [ client call: 'notifyBoom' with: nil timeoutMilliseconds: 3000 hold: 15000 ]
	         on: PRCRemoteError
	         do: [ :each | each ].
	self deny: ( delivered waitTimeoutMilliseconds: 3000 ).
	session ifNil: [ self fail: 'Failure.held never delivered a session' ].
	self assert: session failureId equals: error failureId.
	self assert: session isHeld.
	self assert: session stack size >= 2.
	self assert: session resume
]

{ #category : 'ests\'' }
PRCConnectionTest >> testFailureRegistryKeepsOnlyRecentFailures [  

	| older newer |
	server dispatcher register: 'boom' do: [ :ignored | self error: 'boom' ].
	older := [ client call: 'boom' with: nil timeoutMilliseconds: 3000 ]
		         on: PRCRemoteError
		         do: [ :each | each ].
	20 timesRepeat: [
			[ client call: 'boom' with: nil timeoutMilliseconds: 3000 ]
				on: PRCRemoteError
				do: [ :each | nil ] ].
	self assert: older remoteError isNil.
	self assert: older remoteContext isNil.
	self assert: server sessions first exportedCount equals: 0.
	newer := [ client call: 'boom' with: nil timeoutMilliseconds: 3000 ]
		         on: PRCRemoteError
		         do: [ :each | each ].
	self assert: newer remoteError notNil.
	self assert: (newer remoteError messageText includesSubstring: 'boom').
	self assert: newer remoteContext notNil
]

{ #category : 'tests' }
PRCConnectionTest >> testHandlerErrorCarriesTheRealException [

	| error |
	server dispatcher register: 'boom' do: [ :ignored | nil foo ].
	error := [ client call: 'boom' with: nil timeoutMilliseconds: 3000 ]
		         on: PRCRemoteError
		         do: [ :each | each ].
	self assert: error code equals: 'HandlerError'.
	self assert: (error messageText includesSubstring: 'foo').
	self assert: (error messageText includesSubstring: '(MessageNotUnderstood)').
	self assert: error remoteError notNil.
	self assert: (error remoteError messageText includesSubstring: 'foo').
	self assert: error remoteError class name equals: 'MessageNotUnderstood'
]

{ #category : 'ests\'' }
PRCConnectionTest >> testHandlerErrorRemoteContextIsAWalkableProxy [  

	| error context frames |
	server dispatcher register: 'boom' do: [ :ignored | nil foo ].
	error := [ client call: 'boom' with: nil timeoutMilliseconds: 3000 ]
		         on: PRCRemoteError
		         do: [ :each | each ].
	context := error remoteContext.
	self assert: context notNil.
	self assert: ( PRCRemoteObject isProxy: context ).
	self assert: error remoteContext == context.
	frames := OrderedCollection new.
	[ context notNil and: [ frames size < 100 ] ] whileTrue: [
		frames add: context class name.
		context := context sender ].
	self assert: frames size >= 2.
	self assert: ( frames allSatisfy: [ :each | each = 'Context' ] )
]

{ #category : 'tests' }
PRCConnectionTest >> testHandlerErrorWithNilMessageTextStillFailsTheCall [
	"An exception without messageText must fail the call, not answer nil."

	server dispatcher register: 'silentBoom' do: [ :ignored | Error new signal ].
	self should: [ client call: 'silentBoom' with: nil timeoutMilliseconds: 3000 ] raise: PRCRemoteError
]

{ #category : 'tests' }
PRCConnectionTest >> testHandlerFailureHoldExpiresWithoutResume [
	"Nobody releases this hold, so the timeout ends the park on its own and
	a later resume finds nothing parked."

	| error |
	server dispatcher register: 'parkExpire' do: [ :ignored | self error: 'expiring hold' ].
	error := [ client call: 'parkExpire' with: nil timeoutMilliseconds: 3000 hold: 1200 ]
		         on: PRCRemoteError
		         do: [ :each | each ].
	self assert: error isHeld.
	16 timesRepeat: [
		( server sessions first isHoldingFailure: error failureId ) ifFalse: [
			self deny: error resume.
			^ self ].
		(Delay forMilliseconds: 200) wait ].
	self fail: 'Parked handler never expired its hold'
]

{ #category : 'tests' }
PRCConnectionTest >> testHandlerFailureHoldKeepsWorkerParkedUntilClientResumes [
	"A held failure parks the answering worker inside the failure handler:
	the peer sees isHeld while the park is alive, remote resolution still
	works, and resume wakes the worker; after that nothing is parked and a
	second resume finds nothing to wake."

	| error resumed |
	server dispatcher register: 'park' do: [ :ignored | self error: 'parked failure' ].
	error := [ client call: 'park' with: nil timeoutMilliseconds: 3000 hold: 15000 ]
		         on: PRCRemoteError
		         do: [ :each | each ].
	self assert: error notNil.
	self assert: error failureId notNil.
	self assert: error isHeld.
	self assert: ( server sessions first isHoldingFailure: error failureId ).
	self assert: error remoteError notNil.
	self assert: error remoteContext notNil.
	resumed := [ error resume ] on: Error do: [ :each | each ].
	self assert: resumed.
	16 timesRepeat: [
		( server sessions first isHoldingFailure: error failureId ) ifFalse: [ ^ self ].
		(Delay forMilliseconds: 200) wait ].
	self fail: 'Released handler never finished unwinding'
]

{ #category : 'tests' }
PRCConnectionTest >> testHelloVersionMustMatchTheProtocolVersion [
	"A mixed-version peer must fail at hello instead of degrading later."

	| current |
	current := PRCHelloMessage version: PRCConnection protocolVersion endpoint: 'peer' codecNames: #( 'msgpack' ).
	self assert: ( client validateHelloVersion: current ).
	self deny: ( client validateHelloVersion: ( PRCHelloMessage
			 version: PRCConnection protocolVersion - 1
			 endpoint: 'peer'
			 codecNames: #( 'msgpack' ) ) ).
	self deny: ( client validateHelloVersion: ( PRCHelloMessage version: nil endpoint: 'peer' codecNames: #(  ) ) ).
	self deny: ( client validateHelloVersion: ( PRCHelloMessage fromWireMap: ( Dictionary newFrom: {
			 ('kind' -> 'other').
			 ('version' -> PRCConnection protocolVersion) } ) ) ).
	self deny: ( client validateHelloVersion: nil )

]

{ #category : 'tests' }
PRCConnectionTest >> testHelloWireMapCarriesOptionalWireShape [
	"The shape key is optional in both directions: a legacy map parses to a nil
	shape and a nil-shape announcement never writes the key."

	| hello map |
	hello := PRCHelloMessage
		version: PRCConnection protocolVersion
		endpoint: 'peer'
		codecNames: #( 'soil' )
		shape: PRCConnection wireShapeFingerprint.
	map := hello asWireMap.
	self assert: ( map at: 'shape' ) equals: PRCConnection wireShapeFingerprint.
	self assert: ( ( PRCHelloMessage fromWireMap: map ) shape ) equals: PRCConnection wireShapeFingerprint.
	self deny: ( ( PRCHelloMessage version: 1 endpoint: 'peer' codecNames: #( 'ston' ) ) asWireMap includesKey: 'shape' ).
	self assert: ( ( PRCHelloMessage fromWireMap: ( Dictionary newFrom: {
		('kind' -> 'hello').
		('version' -> 1).
		('endpoint' -> 'peer').
		('codecs' -> #( 'ston' ) ) } ) ) shape ) isNil.
	self assert: PRCConnection wireShapeFingerprint equals: PRCConnection wireShapeFingerprint
]

{ #category : 'tests' }
PRCConnectionTest >> testHelloWithoutCodecAnnouncementKeepsMessagePack [
	"A legacy hello names no codecs, so the frame must stay on the initial MessagePack codec."

	| connection frame |
	connection := PRCConnection new.
	frame := PRCFrame new.
	connection instVarNamed: #frame put: frame.
	connection instVarNamed: #localEndpointId put: 'aaa'.
	connection instVarNamed: #remoteEndpointId put: 'bbb'.
	connection installNegotiatedCodec: ( PRCHelloMessage fromWireMap: ( Dictionary newFrom: {
			 ('kind' -> 'hello').
			 ('version' -> PRCConnection protocolVersion).
			 ('endpoint' -> 'bbb') } ) ).
	self assert: frame codec class equals: PRCMessagePackCodec

]

{ #category : 'tests' }
PRCConnectionTest >> testInboundChangeNotificationsAreAppliedToTheSessionThatReceivedThem [
	"A notification says what the peer changed, and every session caches that peer's
	 classes for itself. If the handler captured one connection instead of using the
	 session the frame arrived on, the wrong session's catalogs would go stale and this
	 one would keep answering from a cache the peer has already invalidated."

	| arrived payload |
	arrived := PRCNotificationStub new.
	payload := Dictionary new
		           at: 'kind' put: 'class';
		           at: 'change' put: 'modified';
		           at: 'className' put: 'PRCEditFixture';
		           yourself.
	server dispatcher dispatch: 'Classes.changed' with: payload in: arrived.
	self assert: arrived classChanges size equals: 1.
	self assert: (arrived classChanges first at: 'className') equals: 'PRCEditFixture'.
	self assert: arrived methodChanges isEmpty.
	arrived := PRCNotificationStub new.
	server dispatcher
		dispatch: 'Methods.changed'
		with: (Dictionary new
				 at: 'selector' put: 'value';
				 yourself)
		in: arrived.
	self assert: arrived methodChanges size equals: 1.
	self assert: arrived classChanges isEmpty
]

{ #category : 'tests' }
PRCConnectionTest >> testInvocationFailureAndBidirectionalCallback [

	| localObject remoteObject reference proxy |
	localObject := OrderedCollection with: 1 with: 2.
	reference := client export: localObject.
	server dispatcher register: 'callClientObject' withSessionDo: [ :value :session | (session proxyFor: value) size ].
	self assert: (client call: 'callClientObject' with: reference timeoutMilliseconds: 3000) equals: 2.
	remoteObject := OrderedCollection with: 'still here'.
	server dispatcher register: 'model' withSessionDo: [ :ignored :session | session export: remoteObject ].
	proxy := client proxyFor: (client call: 'model' with: nil timeoutMilliseconds: 3000).
	self should: [ client invoke: proxy selector: #notASelector arguments: #(  ) ] raise: Error.
	self assert: (client invoke: proxy selector: #size arguments: #(  )) equals: 1
]

{ #category : 'Protocol (tests) - 44 selector(s)' }
PRCConnectionTest >> testLargeCollectionPagesOnlyRequestedObjects [

	| objects reference collection item page owner |
	objects := (1 to: 5000) collect: [ :ignored | Object new ].
	server dispatcher register: 'objects' withSessionDo: [ :ignored :session | session export: objects ].
	owner := server sessions first.
	reference := client call: 'objects' with: nil timeoutMilliseconds: 3000.
	self assert: owner exportedCount equals: 1.
	collection := client collectionFor: reference.
	self assert: collection size equals: 5000.
	item := collection at: 2500.
	self assert: (PRCRemoteObject isProxy: item).
	self assert: owner exportedCount equals: 2.
	page := collection prcPageFrom: 2501 count: 128.
	self assert: (page at: 'items') size equals: 128.
	self assert: (page at: 'next') equals: 2629.
	self deny: (page at: 'done').
	self assert: owner exportedCount equals: 130.
	self assert: collection prcRelease.
	self assert: (client invoke: item selector: #yourself arguments: #(  )) equals: item
]

{ #category : 'tests' }
PRCConnectionTest >> testLastWeakReferenceExpiresButAnAliasKeepsLease [
	| now object first second owner |
	now := 1000.
	owner := server sessions first.
	owner leaseClock: [ now ].
	owner leaseMilliseconds: 100.
	object := Object new.
	server dispatcher register: 'model' withSessionDo: [ :ignored :session |
		session export: object ].
	first := client call: 'model' with: nil timeoutMilliseconds: 3000.
	second := client call: 'model' with: nil timeoutMilliseconds: 3000.
	first := nil.
	Smalltalk garbageCollect.
	now := 1050.
	client renewTrackedReferences.
	now := 1100.
	self assert: owner sweepExpiredExports equals: 0.
	second := nil.
	Smalltalk garbageCollect.
	client renewTrackedReferences.
	now := 1150.
	self assert: owner sweepExpiredExports equals: 1.
	self assert: owner exportedCount equals: 0
]

{ #category : 'tests' }
PRCConnectionTest >> testLiteralContainersSurviveTheWire [
	| set dictionary nested roundTrip |
	set := Set with: 1 with: 'two'.
	dictionary := Dictionary newFrom: { 3 -> 'x' . #key -> (OrderedCollection with: 1 with: 2) }.
	nested := { (Set with: 1) . 'tail' }.
	{ set . dictionary . nested } do: [ :each |
		roundTrip := client call: 'echo' with: each timeoutMilliseconds: 3000.
		self assert: roundTrip equals: each.
		self assert: roundTrip class identicalTo: each class ].
	self assert: client exportedCount equals: 0
]

{ #category : 'Protocol (tests) - 47 selector(s)' }
PRCConnectionTest >> testMethodCatalogBothSidesAndValidation [
	| classReference instanceNames classNames owner |
	PRCClassCatalogService installOn: server dispatcher.
	PRCMethodCatalogService installOn: server dispatcher.
	owner := server sessions first.
	classReference := client call: 'Classes.resolve' with: 'PRCMethodCatalogService' timeoutMilliseconds: 3000.
	self assert: owner exportedCount equals: 1.
	instanceNames := client collectionFor: (client call: 'Methods.open' with:
		(Dictionary newFrom: { 'class' -> classReference. 'side' -> 'instance' }) timeoutMilliseconds: 3000).
	classNames := client collectionFor: (client call: 'Methods.open' with:
		(Dictionary newFrom: { 'class' -> classReference. 'side' -> 'class' }) timeoutMilliseconds: 3000).
	self assert: (((instanceNames prcPageFrom: 1 count: 128) at: 'items') includes: 'open:in:').
	self assert: (((classNames prcPageFrom: 1 count: 128) at: 'items') includes: 'installOn:').
	self assert: owner exportedCount equals: 3.
	self should: [ client call: 'Methods.open' with:
		(Dictionary newFrom: { 'class' -> classReference. 'side' -> 'wrong' }) timeoutMilliseconds: 3000 ] raise: Error.
	self should: [ client call: 'Methods.open' with:
		(Dictionary newFrom: { 'class' -> 'Object'. 'side' -> 'instance' }) timeoutMilliseconds: 3000 ] raise: Error.
	self assert: instanceNames prcRelease.
	self assert: classNames prcRelease.
	self assert: owner exportedCount equals: 1
]

{ #category : 'Protocol (tests) - 46 selector(s)' }
PRCConnectionTest >> testMethodCatalogSnapshotStableAndExpires [
	| now owner catalog classReference names page |
	PRCClassCatalogService installOn: server dispatcher.
	catalog := PRCMethodCatalogService new.
	catalog selectorsBlock: [ :aClass :side | #(zeta: alpha) ].
	catalog installOn: server dispatcher.
	owner := server sessions first.
	now := 1000.
	owner leaseClock: [ now ].
	owner leaseMilliseconds: 100.
	classReference := client call: 'Classes.resolve' with: 'Object' timeoutMilliseconds: 3000.
	names := client collectionFor: (client call: 'Methods.open' with:
		(Dictionary newFrom: { 'class' -> classReference. 'side' -> 'instance' }) timeoutMilliseconds: 3000).
	catalog selectorsBlock: [ :aClass :side | #(changed) ].
	page := names prcPageFrom: 1 count: 128.
	self assert: (page at: 'items') equals: #('alpha' 'zeta:').
	self assert: (page at: 'done').
	self assert: owner exportedCount equals: 2.
	now := 1100.
	self assert: owner sweepExpiredExports equals: 2.
	self should: [ names prcPageFrom: 1 count: 1 ] raise: Error.
	self assert: client isRunning
]

{ #category : 'tests' }
PRCConnectionTest >> testMethodChangeSubscriptionsIncludeLocalEditsAndCleanUp [
	| changes signaled service original protocol event |
	changes := OrderedCollection new.
	signaled := Semaphore new.
	clientDispatcher register: 'Methods.changed' do: [ :payload |
		changes add: payload.
		signaled signal ].
	service := PRCMethodChangeService installOn: server dispatcher.
	original := (PRCEditFixture >> #value) sourceCode.
	protocol := (PRCEditFixture protocolOfSelector: #value) name.
	[ 
		self assert: (client call: 'Methods.subscribe' with: nil timeoutMilliseconds: 3000).
		self deny: (client call: 'Methods.subscribe' with: nil timeoutMilliseconds: 3000).
		self assert: service subscriberCount equals: 1.
		PRCEditFixture compile: 'value ^ 7' classified: protocol.
		self deny: (signaled waitTimeoutMilliseconds: 3000).
		event := changes removeFirst.
		self assert: (event at: 'className') equals: 'PRCEditFixture'.
		self assert: (event at: 'side') equals: 'instance'.
		self assert: (event at: 'selector') equals: 'value'.
		self assert: (event at: 'change') equals: 'modified'.
		PRCEditFixture class compile: 'remoteClassCreated ^ 31' classified: #'remote-examples'.
		self deny: (signaled waitTimeoutMilliseconds: 3000).
		event := changes removeFirst.
		self assert: (event at: 'side') equals: 'class'.
		self assert: (event at: 'selector') equals: 'remoteClassCreated'.
		self assert: (event at: 'change') equals: 'added'.
		PRCEditFixture class removeSelector: #remoteClassCreated.
		self deny: (signaled waitTimeoutMilliseconds: 3000).
		event := changes removeFirst.
		self assert: (event at: 'change') equals: 'removed'.
		self assert: (client call: 'Methods.unsubscribe' with: nil timeoutMilliseconds: 3000).
		self deny: (client call: 'Methods.unsubscribe' with: nil timeoutMilliseconds: 3000).
		self assert: service subscriberCount equals: 0.
		PRCEditFixture compile: 'value ^ 8' classified: protocol.
		self assert: (signaled waitTimeoutMilliseconds: 200).
		self assert: (client call: 'Methods.subscribe' with: nil timeoutMilliseconds: 3000).
		client close.
		1 to: 100 do: [ :ignored |
			service subscriberCount = 0 ifFalse: [ (Delay forMilliseconds: 20) wait ] ].
		self assert: service subscriberCount equals: 0
	] ensure: [
		PRCEditFixture compile: original classified: protocol.
		(PRCEditFixture class selectors includes: #remoteClassCreated)
			ifTrue: [ PRCEditFixture class removeSelector: #remoteClassCreated ] ]
]

{ #category : 'tests' }
PRCConnectionTest >> testMethodCompileChecksRevisionAndPreservesProtocol [
	| classReference params read result original instanceProtocol classProtocol classRead |
	PRCClassCatalogService installOn: server dispatcher.
	PRCMethodCatalogService installOn: server dispatcher.
	classReference := client call: 'Classes.resolve' with: 'PRCEditFixture' timeoutMilliseconds: 3000.
	params := Dictionary newFrom: {
		'class' -> classReference. 'side' -> 'instance'. 'selector' -> 'value' }.
	read := client call: 'Methods.read' with: params timeoutMilliseconds: 3000.
	classRead := client call: 'Methods.read' with: (Dictionary newFrom: {
		'class' -> classReference. 'side' -> 'class'. 'selector' -> 'answer' }) timeoutMilliseconds: 3000.
	original := read at: 'source'.
	instanceProtocol := (PRCEditFixture protocolOfSelector: #value) name.
	classProtocol := (PRCEditFixture class protocolOfSelector: #answer) name.
	[
		params at: 'expectedRevision' put: (read at: 'revision').
		params at: 'source' put: 'value ^ ('.
		result := client call: 'Methods.compile' with: params timeoutMilliseconds: 3000.
		self assert: (result at: 'code') equals: 'SyntaxError'.
		params at: 'source' put: 'anotherSelector ^ 3'.
		result := client call: 'Methods.compile' with: params timeoutMilliseconds: 3000.
		self assert: (result at: 'code') equals: 'SelectorMismatch'.
		self assert: PRCEditFixture new value equals: 1.
		params at: 'source' put: 'value ^ 42'.
		result := client call: 'Methods.compile' with: params timeoutMilliseconds: 3000.
		self assert: (result at: 'ok').
		self assert: PRCEditFixture new value equals: 42.
		self assert: (PRCEditFixture protocolOfSelector: #value) name equals: instanceProtocol.
		self assert: (result at: 'revision') equals:
			((client call: 'Methods.read' with: params timeoutMilliseconds: 3000) at: 'revision').
		params at: 'source' put: 'value ^ 99'.
		result := client call: 'Methods.compile' with: params timeoutMilliseconds: 3000.
		self assert: (result at: 'code') equals: 'Conflict'.
		self assert: PRCEditFixture new value equals: 42.
		params at: 'side' put: 'class'.
		params at: 'selector' put: 'answer'.
		params at: 'expectedRevision' put: (classRead at: 'revision').
		params at: 'source' put: 'answer ^ 24'.
		result := client call: 'Methods.compile' with: params timeoutMilliseconds: 3000.
		self assert: (result at: 'ok').
		self assert: PRCEditFixture answer equals: 24.
		self assert: (PRCEditFixture class protocolOfSelector: #answer) name equals: classProtocol.
	] ensure: [
		PRCEditFixture compile: original classified: instanceProtocol.
		PRCEditFixture class compile: (classRead at: 'source') classified: classProtocol ]
]

{ #category : 'Protocol (tests) - 50 selector(s)' }
PRCConnectionTest >> testMethodCreateBothSidesAndDuplicateProtection [
	| classReference params result duplicate methods |
	PRCClassCatalogService installOn: server dispatcher.
	PRCMethodCatalogService installOn: server dispatcher.
	classReference := client call: 'Classes.resolve' with: 'PRCEditFixture' timeoutMilliseconds: 3000.
	params := Dictionary newFrom: {
		'class' -> classReference. 'side' -> 'instance'.
		'protocol' -> 'remote-examples'. 'source' -> 'remoteCreated ^ 17' }.
	[ 
		params at: 'source' put: 'brokenMethod ^ ('.
		result := client call: 'Methods.create' with: params timeoutMilliseconds: 3000.
		self assert: (result at: 'code') equals: 'SyntaxError'.
		self deny: (PRCEditFixture selectors includes: #brokenMethod).
		params at: 'source' put: 'remoteCreated ^ 17'.
		result := client call: 'Methods.create' with: params timeoutMilliseconds: 3000.
		self assert: (result at: 'ok').
		self assert: (result at: 'selector') equals: 'remoteCreated'.
		self assert: PRCEditFixture new remoteCreated equals: 17.
		self assert: (PRCEditFixture protocolOfSelector: #remoteCreated) name equals: #'remote-examples'.
		self assert: (result at: 'revision') equals:
			((client call: 'Methods.read' with: (Dictionary newFrom: {
				'class' -> classReference. 'side' -> 'instance'. 'selector' -> 'remoteCreated' })
				timeoutMilliseconds: 3000) at: 'revision').
		params at: 'source' put: 'remoteCreated ^ 99'.
		duplicate := client call: 'Methods.create' with: params timeoutMilliseconds: 3000.
		self assert: (duplicate at: 'code') equals: 'AlreadyExists'.
		self assert: PRCEditFixture new remoteCreated equals: 17.
		methods := client collectionFor: (client call: 'Methods.open' with: (Dictionary newFrom: {
			'class' -> classReference. 'side' -> 'instance' }) timeoutMilliseconds: 3000).
		self assert: (((methods prcPageFrom: 1 count: 128) at: 'items') includes: 'remoteCreated').
		methods prcRelease.
		params at: 'side' put: 'class'.
		params at: 'source' put: 'remoteClassCreated ^ 23'.
		result := client call: 'Methods.create' with: params timeoutMilliseconds: 3000.
		self assert: (result at: 'ok').
		self assert: PRCEditFixture remoteClassCreated equals: 23.
		self assert: (PRCEditFixture class protocolOfSelector: #remoteClassCreated) name equals: #'remote-examples'.
		params at: 'protocol' put: nil.
		self should: [ client call: 'Methods.create' with: params timeoutMilliseconds: 3000 ] raise: Error.
		self assert: client isRunning
	] ensure: [
		(PRCEditFixture selectors includes: #remoteCreated)
			ifTrue: [ PRCEditFixture removeSelector: #remoteCreated ].
		(PRCEditFixture class selectors includes: #remoteClassCreated)
			ifTrue: [ PRCEditFixture class removeSelector: #remoteClassCreated ] ]
]

{ #category : 'Protocol (tests) - 48 selector(s)' }
PRCConnectionTest >> testMethodProtocolSnapshotsAndFilteredSelectors [
	| classReference instanceParams classParams protocols selectors classProtocols classSelectors empty owner |
	PRCClassCatalogService installOn: server dispatcher.
	PRCMethodCatalogService installOn: server dispatcher.
	PRCEditFixture compile: 'remoteProtocol ^ 17' classified: #'remote-protocol'.
	PRCEditFixture class compile: 'remoteClassProtocol ^ 23' classified: #'remote-class-protocol'.
	[ 
		owner := server sessions first.
		classReference := client call: 'Classes.resolve' with: 'PRCEditFixture' timeoutMilliseconds: 3000.
		instanceParams := Dictionary newFrom: { 'class' -> classReference. 'side' -> 'instance' }.
		classParams := Dictionary newFrom: { 'class' -> classReference. 'side' -> 'class' }.
		protocols := client collectionFor: (client call: 'Methods.protocols' with: instanceParams timeoutMilliseconds: 3000).
		self assert: (((protocols prcPageFrom: 1 count: 128) at: 'items') includes: 'examples').
		self assert: (((protocols prcPageFrom: 1 count: 128) at: 'items') includes: 'remote-protocol').
		instanceParams at: 'protocol' put: 'remote-protocol'.
		selectors := client collectionFor: (client call: 'Methods.open' with: instanceParams timeoutMilliseconds: 3000).
		self assert: owner exportedCount equals: 3.
		self assert: ((selectors prcPageFrom: 1 count: 128) at: 'items') equals: #('remoteProtocol').
		self assert: owner exportedCount equals: 3.
		classProtocols := client collectionFor: (client call: 'Methods.protocols' with: classParams timeoutMilliseconds: 3000).
		self assert: (((classProtocols prcPageFrom: 1 count: 128) at: 'items') includes: 'remote-class-protocol').
		classParams at: 'protocol' put: 'remote-class-protocol'.
		classSelectors := client collectionFor: (client call: 'Methods.open' with: classParams timeoutMilliseconds: 3000).
		self assert: ((classSelectors prcPageFrom: 1 count: 128) at: 'items') equals: #('remoteClassProtocol').
		classParams at: 'protocol' put: 'unknown-protocol'.
		empty := client collectionFor: (client call: 'Methods.open' with: classParams timeoutMilliseconds: 3000).
		self assert: ((empty prcPageFrom: 1 count: 1) at: 'items') equals: #().
		classParams at: 'protocol' put: 42.
		self should: [ client call: 'Methods.open' with: classParams timeoutMilliseconds: 3000 ] raise: Error.
		PRCEditFixture removeSelector: #remoteProtocol.
		self assert: ((selectors prcPageFrom: 1 count: 1) at: 'items') equals: #('remoteProtocol').
		self assert: (((protocols prcPageFrom: 1 count: 128) at: 'items') includes: 'remote-protocol').
		protocols prcRelease.
		selectors prcRelease.
		classProtocols prcRelease.
		classSelectors prcRelease.
		empty prcRelease.
		self assert: owner exportedCount equals: 1
	] ensure: [
		(PRCEditFixture selectors includes: #remoteProtocol)
			ifTrue: [ PRCEditFixture removeSelector: #remoteProtocol ].
		(PRCEditFixture class selectors includes: #remoteClassProtocol)
			ifTrue: [ PRCEditFixture class removeSelector: #remoteClassProtocol ] ]
]

{ #category : 'tests' }
PRCConnectionTest >> testMethodRemoveChecksRevisionAndNotifiesBothSides [
	| classReference params read result signal events |
	PRCClassCatalogService installOn: server dispatcher.
	PRCMethodCatalogService installOn: server dispatcher.
	PRCMethodChangeService installOn: server dispatcher.
	PRCEditFixture compile: 'remoteToRemove ^ 1' classified: #'remote-examples'.
	PRCEditFixture class compile: 'remoteClassToRemove ^ 2' classified: #'remote-examples'.
	signal := Semaphore new.
	events := OrderedCollection new.
	clientDispatcher register: 'Methods.changed' do: [ :event |
		events add: event.
		signal signal ].
	[ 
		classReference := client call: 'Classes.resolve' with: 'PRCEditFixture' timeoutMilliseconds: 3000.
		params := Dictionary newFrom: {
			'class' -> classReference. 'side' -> 'instance'. 'selector' -> 'remoteToRemove' }.
		read := client call: 'Methods.read' with: params timeoutMilliseconds: 3000.
		params at: 'expectedRevision' put: (read at: 'revision').
		PRCEditFixture compile: 'remoteToRemove ^ 3' classified: #'remote-examples'.
		result := client call: 'Methods.remove' with: params timeoutMilliseconds: 3000.
		self assert: (result at: 'code') equals: 'Conflict'.
		self assert: PRCEditFixture new remoteToRemove equals: 3.
		params at: 'expectedRevision' put: ((client call: 'Methods.read' with: params timeoutMilliseconds: 3000) at: 'revision').
		self assert: (client call: 'Methods.subscribe' with: nil timeoutMilliseconds: 3000).
		result := client call: 'Methods.remove' with: params timeoutMilliseconds: 3000.
		self assert: (result at: 'ok').
		self assert: (result at: 'selector') equals: 'remoteToRemove'.
		self deny: (signal waitTimeoutMilliseconds: 3000).
		self assert: ((events removeFirst) at: 'change') equals: 'removed'.
		self deny: (PRCEditFixture selectors includes: #remoteToRemove).
		self should: [ client call: 'Methods.remove' with: params timeoutMilliseconds: 3000 ] raise: Error.
		params at: 'selector' put: 'yourself'.
		self should: [ client call: 'Methods.remove' with: params timeoutMilliseconds: 3000 ] raise: Error.
		params at: 'side' put: 'class'.
		params at: 'selector' put: 'remoteClassToRemove'.
		params at: 'expectedRevision' put: ((client call: 'Methods.read' with: params timeoutMilliseconds: 3000) at: 'revision').
		result := client call: 'Methods.remove' with: params timeoutMilliseconds: 3000.
		self assert: (result at: 'ok').
		self deny: (signal waitTimeoutMilliseconds: 3000).
		self assert: ((events removeFirst) at: 'side') equals: 'class'.
		self deny: (PRCEditFixture class selectors includes: #remoteClassToRemove).
		self assert: (client call: 'Methods.unsubscribe' with: nil timeoutMilliseconds: 3000).
		self assert: client isRunning
	] ensure: [
		(PRCEditFixture selectors includes: #remoteToRemove)
			ifTrue: [ PRCEditFixture removeSelector: #remoteToRemove ].
		(PRCEditFixture class selectors includes: #remoteClassToRemove)
			ifTrue: [ PRCEditFixture class removeSelector: #remoteClassToRemove ] ]
]

{ #category : 'tests' }
PRCConnectionTest >> testMethodSourceBothSidesAndErrors [
	| owner classReference instanceSource classSource parameters |
	PRCClassCatalogService installOn: server dispatcher.
	PRCMethodCatalogService installOn: server dispatcher.
	owner := server sessions first.
	classReference := client call: 'Classes.resolve' with: 'PRCMethodCatalogService' timeoutMilliseconds: 3000.
	parameters := Dictionary newFrom: {
		'class' -> classReference. 'side' -> 'instance'. 'selector' -> 'source:in:' }.
	instanceSource := client call: 'Methods.source' with: parameters timeoutMilliseconds: 3000.
	self assert: instanceSource equals: (PRCMethodCatalogService >> #source:in:) sourceCode.
	parameters at: 'side' put: 'class'.
	parameters at: 'selector' put: 'installOn:'.
	classSource := client call: 'Methods.source' with: parameters timeoutMilliseconds: 3000.
	self assert: classSource equals: (PRCMethodCatalogService class >> #installOn:) sourceCode.
	self assert: owner exportedCount equals: 1.
	parameters at: 'selector' put: 'yourself'.
	self should: [ client call: 'Methods.source' with: parameters timeoutMilliseconds: 3000 ] raise: Error.
	parameters at: 'selector' put: 'missingSelector'.
	self should: [ client call: 'Methods.source' with: parameters timeoutMilliseconds: 3000 ] raise: Error.
	parameters at: 'selector' put: 3.
	self should: [ client call: 'Methods.source' with: parameters timeoutMilliseconds: 3000 ] raise: Error.
	parameters at: 'selector' put: 'installOn:'.
	parameters at: 'side' put: 'invalid'.
	self should: [ client call: 'Methods.source' with: parameters timeoutMilliseconds: 3000 ] raise: Error.
	self assert: (client release: classReference timeoutMilliseconds: 3000).
	self should: [ client call: 'Methods.source' with: parameters timeoutMilliseconds: 3000 ] raise: Error.
	self assert: client isRunning
]

{ #category : 'tests' }
PRCConnectionTest >> testNestedBidirectionalCall [
	clientDispatcher register: 'double' do: [ :number | number * 2 ].
	server dispatcher register: 'callback' do: [ :number |
		server sessions first call: 'double' with: number timeoutMilliseconds: 3000 ].
	self assert: (client call: 'callback' with: 21 timeoutMilliseconds: 3000) equals: 42
]

{ #category : 'tests' }
PRCConnectionTest >> testNestedDepthFailsFastInsteadOfDeadlocking [
	| limited peer callbacks |
	limited := PRCServer new.
	limited handlersInteractive: 1 bulk: 1 queued: 2 nested: 1.
	limited dispatcher register: 'outer' withSessionDo: [ :ignored :session |
		session call: 'callback' with: nil timeoutMilliseconds: 3000 ].
	limited dispatcher register: 'inner' do: [ :ignored | 'unexpected' ].
	limited startOnPort: 0.
	callbacks := PRCDispatcher new.
	peer := PRCConnection connectTo: '127.0.0.1' port: limited port
		dispatcher: callbacks.
	[ callbacks register: 'callback' do: [ :ignored |
			[ peer call: 'inner' with: nil timeoutMilliseconds: 3000 ]
				on: PRCRemoteError do: [ :error | error code ] ].
		self assert: (peer call: 'outer' with: nil timeoutMilliseconds: 3000)
			equals: 'CallbackDepth' ]
		ensure: [ peer close. limited stop ]
]

{ #category : 'tests' }
PRCConnectionTest >> testNestedHandlerErrorSurvivesTheChainUnwrapped [

	| error |
	clientDispatcher register: 'innerBoom' do: [ :ignored | nil foo ].
	server dispatcher
		register: 'outerBoom'
		do: [ :ignored | server sessions first call: 'innerBoom' with: nil timeoutMilliseconds: 3000 ].
	error := [ client call: 'outerBoom' with: nil timeoutMilliseconds: 3000 ]
		         on: PRCRemoteError
		         do: [ :each | each ].
	self assert: error code equals: 'HandlerError'.
	self deny: (error messageText includesSubstring: 'HandlerError: HandlerError').
	self assert: (error messageText includesSubstring: 'foo').
	self deny: (PRCRemoteObject isProxy: error remoteError).
	self assert: error remoteError class equals: MessageNotUnderstood
]

{ #category : 'tests' }
PRCConnectionTest >> testNotificationsAndRemoteError [
	| received notice |
	received := Semaphore new.
	clientDispatcher register: 'notice' do: [ :value | notice := value. received signal ].
	server dispatcher register: 'sendNotice' do: [ :ignored |
		server sessions first notify: 'notice' with: 'hello'.
		true ].
	client call: 'sendNotice' with: nil timeoutMilliseconds: 3000.
	self deny: (received waitTimeoutMilliseconds: 3000).
	self assert: notice equals: 'hello'.
	server dispatcher register: 'fail' do: [ :ignored | self error: 'intentional' ].
	self should: [ client call: 'fail' with: nil timeoutMilliseconds: 3000 ] raise: Error
]

{ #category : 'tests' }
PRCConnectionTest >> testObjectResultsBecomeReferencesWithoutTraversingArray [

	| object array proxy element |
	object := OrderedCollection with: 42.
	array := Array with: object.
	server dispatcher register: 'array' withSessionDo: [ :ignored :session | session export: array ].
	proxy := client proxyFor: (client call: 'array' with: nil timeoutMilliseconds: 3000).
	self assert: server sessions first exportedCount equals: 1.
	element := client invoke: proxy selector: #first arguments: #(  ).
	self assert: (PRCRemoteObject isProxy: element).
	self assert: ((client referenceFor: element) metadata at: 'className') equals: 'OrderedCollection'.
	self assert: (client invoke: element selector: #first arguments: #(  )) equals: 42.
	self assert: server sessions first exportedCount equals: 2
]

{ #category : 'Protocol (tests) - 43 selector(s)' }
PRCConnectionTest >> testPackageCatalogAndFilteredClassSnapshots [
	| classes catalog owner packages filtered empty all params |
	classes := { String. Object. ProtoObject }.
	catalog := PRCClassCatalogService new.
	catalog classesBlock: [ classes ].
	catalog installOn: server dispatcher.
	owner := server sessions first.
	packages := client collectionFor:
		(client call: 'Packages.open' with: nil timeoutMilliseconds: 3000).
	self assert: ((packages prcPageFrom: 1 count: 128) at: 'items')
		equals: #('Collections-Strings' 'Kernel').
	params := Dictionary newFrom: { 'package' -> 'Kernel' }.
	filtered := client collectionFor:
		(client call: 'Classes.open' with: params timeoutMilliseconds: 3000).
	self assert: ((filtered prcPageFrom: 1 count: 128) at: 'items')
		equals: #('Object' 'ProtoObject').
	self assert: owner exportedCount equals: 2.
	classes := { String }.
	self assert: ((filtered prcPageFrom: 1 count: 128) at: 'items')
		equals: #('Object' 'ProtoObject').
	self assert: ((packages prcPageFrom: 1 count: 128) at: 'items')
		equals: #('Collections-Strings' 'Kernel').
	params at: 'package' put: 'Missing'.
	empty := client collectionFor:
		(client call: 'Classes.open' with: params timeoutMilliseconds: 3000).
	self assert: ((empty prcPageFrom: 1 count: 1) at: 'items') equals: #().
	params at: 'package' put: 42.
	self should: [ client call: 'Classes.open' with: params timeoutMilliseconds: 3000 ] raise: Error.
	self should: [ client call: 'Classes.open' with: 42 timeoutMilliseconds: 3000 ] raise: Error.
	all := client collectionFor:
		(client call: 'Classes.open' with: nil timeoutMilliseconds: 3000).
	self assert: ((all prcPageFrom: 1 count: 128) at: 'items') equals: #('String').
	self assert: owner exportedCount equals: 4.
	packages prcRelease.
	filtered prcRelease.
	empty prcRelease.
	all prcRelease.
	self assert: owner exportedCount equals: 0
]

{ #category : 'Protocol (tests) - 45 selector(s)' }
PRCConnectionTest >> testPageByteLimitAndLargeScalarAsReference [
	| values reference collection page payload owner |
	values := Array new: 10 withAll: (String new: 100000 withAll: $x).
	server dispatcher register: 'values' withSessionDo: [ :ignored :session |
		session export: values ].
	owner := server sessions first.
	reference := client call: 'values' with: nil timeoutMilliseconds: 3000.
	collection := client collectionFor: reference.
	page := collection prcPageFrom: 1 count: 10.
	self assert: (page at: 'items') size equals: 2.
	self assert: (page at: 'next') equals: 3.
	self assert: owner exportedCount equals: 1.
	payload := ByteArray new: 300000 withAll: 42.
	server dispatcher register: 'blobArray' withSessionDo: [ :ignored :session |
		session export: { payload } ].
	collection := client collectionFor: (client call: 'blobArray' with: nil timeoutMilliseconds: 3000).
	page := collection prcPageFrom: 1 count: 1.
	self assert: (PRCRemoteObject isProxy: (page at: 'items') first).
	self assert: ((page at: 'items') first size) equals: 300000
]

{ #category : 'tests' }
PRCConnectionTest >> testProxyArgumentReturnsToOwningImage [

	| collection object collectionProxy objectProxy returned |
	collection := OrderedCollection new.
	object := Object new.
	server dispatcher register: 'collection' withSessionDo: [ :ignored :session | session export: collection ].
	server dispatcher register: 'object' withSessionDo: [ :ignored :session | session export: object ].
	collectionProxy := client proxyFor: (client call: 'collection' with: nil timeoutMilliseconds: 3000).
	objectProxy := client proxyFor: (client call: 'object' with: nil timeoutMilliseconds: 3000).
	returned := client invoke: collectionProxy selector: #add: arguments: { objectProxy }.
	self assert: returned equals: objectProxy.
	self assert: collection first identicalTo: object.
	self assert: server sessions first exportedCount equals: 2
]

{ #category : 'tests' }
PRCConnectionTest >> testQueueOverloadAndCancellation [
	| limited peer entered gate first second third rejected code session |
	limited := PRCServer new.
	limited handlersInteractive: 1 bulk: 1 queued: 2 nested: 2.
	entered := Semaphore new.
	gate := Semaphore new.
	limited dispatcher register: 'blocked' do: [ :value |
		entered signal.
		gate wait.
		value ].
	limited startOnPort: 0.
	peer := PRCConnection connectTo: '127.0.0.1'
		port: limited port dispatcher: PRCDispatcher new.
	[ session := limited sessions first.
		first := peer request: 'blocked' with: 1.
		self deny: (entered waitTimeoutMilliseconds: 3000).
		second := peer request: 'blocked' with: 2.
		third := peer request: 'blocked' with: 3.
		1 to: 100 do: [ :ignored |
			((session diagnostics at: 'queuedInteractive') = 2)
				ifTrue: [ ^ self assertQueueOverloadFor: peer
					session: session first: first second: second third: third gate: gate ].
			(Delay forMilliseconds: 10) wait ].
		self fail: 'RPC requests did not enter the bounded queue' ]
		ensure: [ gate signal. peer close. limited stop ]
]

{ #category : 'tests' }
PRCConnectionTest >> testReachableBareReferenceIsRenewedInBatch [
	| now object reference owner |
	now := 1000.
	owner := server sessions first.
	owner leaseClock: [ now ].
	owner leaseMilliseconds: 100.
	object := OrderedCollection with: 42.
	server dispatcher register: 'model' withSessionDo: [ :ignored :session |
		session export: object ].
	reference := client call: 'model' with: nil timeoutMilliseconds: 3000.
	self assert: (reference isKindOf: PRCReference).
	now := 1090.
	client renewTrackedReferences.
	now := 1180.
	self assert: owner sweepExpiredExports equals: 0.
	self assert: owner exportedCount equals: 1.
	self assert: (client proxyFor: reference) first equals: 42
]

{ #category : 'tests' }
PRCConnectionTest >> testReferencesCannotCrossSessionsAndClearOnClose [
	| other reference |
	reference := client export: Object new.
	other := PRCConnection
		connectTo: '127.0.0.1' port: server port dispatcher: PRCDispatcher new.
	[
		self deny: (client sessionId = other sessionId).
		self should: [ other request: 'echo' with: reference ] raise: Error.
		self should: [ other request: 'echo' with: (Dictionary newFrom: {
			'$prc' -> 'ref' }) ] raise: Error.
		self assert: (other call: 'echo' with: 7 timeoutMilliseconds: 3000) equals: 7
	] ensure: [ other close ].
	self assert: client exportedCount equals: 1.
	client close.
	self assert: client exportedCount equals: 0.
	self should: [ client export: Object new ] raise: Error
]

{ #category : 'tests - remote collection protocol' }
PRCConnectionTest >> testRemoteCollectionBlockFreeMessagesStillForward [
	| remote reversed |
	server dispatcher register: 'forwardingSequence' withSessionDo: [ :ignored :session |
		session export: ( 1 to: 5 ) asArray ].
	remote := client proxyFor: ( client call: 'forwardingSequence' with: nil timeoutMilliseconds: 3000 ).
	reversed := remote reverse.
	self assert: ( PRCRemoteObject isProxy: reversed ).
	self assert: ( PRCRemoteObject localClassOf: reversed ) equals: PRCRemoteCollection.
	self assert: ( reversed collect: [ :each | each ] ) asArray equals: #( 5 4 3 2 1 )
]

{ #category : 'tests - remote collection protocol' }
PRCConnectionTest >> testRemoteCollectionBlockProtocolMatchesLocalResults [
	| remote local |
	server dispatcher register: 'protocolSequence' withSessionDo: [ :ignored :session |
		session export: ( 1 to: 10 ) asArray ].
	remote := client proxyFor: ( client call: 'protocolSequence' with: nil timeoutMilliseconds: 3000 ).
	local := ( 1 to: 10 ) asArray.
	self assert: ( remote fold: [ :a :b | a + b ] ) equals: ( local fold: [ :a :b | a + b ] ).
	self assert: ( remote reduceLeft: [ :a :b | a - b ] ) equals: ( local reduceLeft: [ :a :b | a - b ] ).
	self assert: ( remote reduceRight: [ :a :b | a - b ] ) equals: ( local reduceRight: [ :a :b | a - b ] ).
	self assert: ( remote sum: [ :each | each * 2 ] ) equals: ( local sum: [ :each | each * 2 ] ).
	self assert: ( remote detectMax: [ :each | each * -1 ] ) equals: ( local detectMax: [ :each | each * -1 ] ).
	self assert: ( remote detect: [ :each | each > 3 ] ifFound: [ :each | each * 10 ] )
		equals: ( local detect: [ :each | each > 3 ] ifFound: [ :each | each * 10 ] ).
	self assert: ( remote select: [ :each | each odd ] thenCollect: [ :each | each * 10 ] ) asArray
		equals: ( local select: [ :each | each odd ] thenCollect: [ :each | each * 10 ] ) asArray.
	self assert: ( remote flatCollect: [ :each | Array with: each with: each * 10 ] ) asArray
		equals: ( local flatCollect: [ :each | Array with: each with: each * 10 ] ) asArray.
	self assert: ( remote collect: [ :each | each ] from: 3 to: 5 ) asArray
		equals: ( local collect: [ :each | each ] from: 3 to: 5 ) asArray.
	self assert: ( remote findLast: [ :each | each < 6 ] ) equals: ( local findLast: [ :each | each < 6 ] ).
	self assert: ( remote overlappingPairsCollect: [ :a :b | a + b ] ) asArray
		equals: ( local overlappingPairsCollect: [ :a :b | a + b ] ) asArray.
	self assert: ( remote withIndexCollect: [ :each :index | each + index ] ) asArray
		equals: ( local withIndexCollect: [ :each :index | each + index ] ) asArray.
	self assert: ( remote groupsOf: 3 atATimeCollect: [ :a :b :c | a + b + c ] ) asArray
		equals: ( local groupsOf: 3 atATimeCollect: [ :a :b :c | a + b + c ] ) asArray.
	self assert: ( remote piecesCutWhere: [ :a :b | a = 3 and: [ b = 4 ] ] ) asArray
		equals: ( local piecesCutWhere: [ :a :b | a = 3 and: [ b = 4 ] ] ) asArray.
	self assert: ( remote groupByRuns: [ :each | each odd ] ) asArray
		equals: ( local groupByRuns: [ :each | each odd ] ) asArray.
	self assert: ( remote sorted: [ :a :b | a >= b ] ) asArray
		equals: ( local sorted: [ :a :b | a >= b ] ) asArray.
	self assert: ( remote readStreamDo: [ :stream | stream upToEnd ] ) asArray
		equals: ( local readStreamDo: [ :stream | stream upToEnd ] ) asArray.
	self assert: ( remote with: ( 10 to: 19 ) asArray collect: [ :a :b | a + b ] ) asArray
		equals: ( local with: ( 10 to: 19 ) asArray collect: [ :a :b | a + b ] ) asArray
]

{ #category : 'tests - remote collection protocol' }
PRCConnectionTest >> testRemoteCollectionBlockProtocolSpansPageBoundaries [
	| remote pairs runs |
	server dispatcher register: 'pagedProtocolSequence' withSessionDo: [ :ignored :session |
		session export: ( 1 to: 10 ) asArray ].
	remote := client proxyFor: ( client call: 'pagedProtocolSequence' with: nil timeoutMilliseconds: 3000 ).
	remote prcPageSize: 2.
	pairs := OrderedCollection new.
	remote pairsDo: [ :a :b | pairs add: a -> b ].
	self assert: pairs asArray equals: ( #( #( 1 2 ) #( 3 4 ) #( 5 6 ) #( 7 8 ) #( 9 10 ) ) collect: [ :each | each first -> each second ] ).
	runs := remote groupByRuns: [ :each | each <= 3 ].
	self assert: runs asArray equals: #( #( 1 2 3 ) #( 4 5 6 7 8 9 10 ) ).
	self assert: ( remote overlappingPairsDo: [ :a :b | a + b ] ) equals: ( 1 to: 10 ) asArray
]

{ #category : 'tests - remote collection protocol' }
PRCConnectionTest >> testRemoteCollectionDelegatesBlockMessagesWithoutALocalMethod [
	| remote |
	server dispatcher register: 'delegatedSequence' withSessionDo: [ :ignored :session |
		session export: ( 1 to: 5 ) asArray ].
	remote := client proxyFor: ( client call: 'delegatedSequence' with: nil timeoutMilliseconds: 3000 ).
	"These selectors have no explicit proxy method: they run the real local implementation on a materialized copy."
	self assert: ( remote sortedAs: [ :a :b | a >= b ] ) class equals: SortedCollection.
	self assert: ( remote sortedAs: [ :a :b | a >= b ] ) asArray equals: #( 5 4 3 2 1 ).
	self assert: ( remote collect: [ :each | each ] into: Set new ) class equals: Set.
	self assert: ( remote collect: [ :each | each ] from: 2 to: 3 ) asArray equals: #( 2 3 ).
	self assert: ( remote with: ( 2 to: 6 ) asArray collect: [ :a :b | a * b ] ) asArray
		equals: #( 2 6 12 20 30 )
]

{ #category : 'tests - remote collection protocol' }
PRCConnectionTest >> testRemoteCollectionEmptyBlockSemantics [
	| empty |
	server dispatcher register: 'emptyProtocolSequence' withSessionDo: [ :ignored :session |
		session export: #() ].
	empty := client proxyFor: ( client call: 'emptyProtocolSequence' with: nil timeoutMilliseconds: 3000 ).
	self should: [ empty fold: [ :a :b | a + b ] ] raise: Error.
	"Delegated methods answer the materialized local copy when local semantics return self."
	self assert: ( empty detect: [ :each | true ] ifFound: [ :each | each ] ) isEmpty.
	self assert: ( empty detectMax: [ :each | each ] ) isNil.
	self assert: ( empty sum: [ :each | each ] ) equals: 0.
	self assert: ( empty detectIndex: [ :each | true ] ifNone: [ 0 ] ) equals: 0.
	self assert: ( empty at: 1 ifAbsent: [ 'none' ] ) equals: 'none'.
	self assert: ( empty pairsCollect: [ :a :b | a + b ] ) isEmpty.
	self assert: ( empty groupByRuns: [ :each | each ] ) isEmpty
]

{ #category : 'Protocol (Protocol (tests) - 45 selector(s)) - 2 selector(s)' }
PRCConnectionTest >> testRemoteCollectionEmptyIdentityAndEnumeration [
	| empty ordered same indexSum seps |
	server dispatcher register: 'emptyList' withSessionDo: [ :ignored :session |
		session export: #() ].
	server dispatcher register: 'orderedList' withSessionDo: [ :ignored :session |
		session export: (1 to: 3) asOrderedCollection ].
	empty := client proxyFor: (client call: 'emptyList' with: nil timeoutMilliseconds: 3000).
	self assert: ( PRCRemoteObject localClassOf: empty ) equals: PRCRemoteCollection.
	self assert: empty isEmpty.
	self deny: empty notEmpty.
	self assert: (empty ifEmpty: [ 'none' ]) equals: 'none'.
	self assert: (empty ifEmpty: [ 'yes' ] ifNotEmpty: [ 'no' ]) equals: 'yes'.
	self assert: (empty ifNotEmpty: [ 'bad' ]) == empty.
	ordered := client collectionFor: (client call: 'orderedList' with: nil timeoutMilliseconds: 3000).
	self assert: ( PRCRemoteObject localClassOf: ordered ) equals: PRCRemoteCollection.
	self deny: ordered isEmpty.
	self assert: (ordered ifEmpty: [ 'none' ]) == ordered.
	self assert: (ordered ifEmpty: [ 'yes' ] ifNotEmpty: [ 'no' ]) equals: 'no'.
	self assert: (ordered ifNotEmpty: [ 'good' ]) equals: 'good'.
	self assert: ordered size equals: 3.
	self assert: ordered first equals: 1.
	self assert: ordered last equals: 3.
	same := client proxyFor: (client referenceFor: ordered).
	self assert: same == ordered.
	self assert: (ordered do: [ :each | each ]) == ordered.
	indexSum := 0.
	ordered doWithIndex: [ :each :index | indexSum := indexSum + index + each ].
	self assert: indexSum equals: 12.
	seps := 0.
	ordered do: [ :each | ] separatedBy: [ seps := seps + 1 ].
	self assert: seps equals: 2
]

{ #category : 'Protocol (Protocol (tests) - 46 selector(s)) - 2 selector(s)' }
PRCConnectionTest >> testRemoteCollectionForwardsNonBlockMessagesAndNestedItems [
	| numbers nested reference collection reversed inner owner |
	owner := server sessions first.
	numbers := (1 to: 5) asArray.
	nested := Array with: (1 to: 2) asArray.
	server dispatcher register: 'numbers' withSessionDo: [ :ignored :session |
		session export: numbers ].
	server dispatcher register: 'nested' withSessionDo: [ :ignored :session |
		session export: nested ].
	collection := client proxyFor: (client call: 'numbers' with: nil timeoutMilliseconds: 3000).
	reversed := collection reverse.
	self assert: ( PRCRemoteObject localClassOf: reversed ) equals: PRCRemoteCollection.
	self assert: (reversed collect: [ :each | each ]) asArray equals: #(5 4 3 2 1).
	self assert: owner exportedCount equals: 2.
	reversed prcRelease.
	self assert: owner exportedCount equals: 1.
	reference := client call: 'nested' with: nil timeoutMilliseconds: 3000.
	collection := client proxyFor: reference.
	inner := collection at: 1.
	self assert: inner equals: (1 to: 2) asArray.
	self assert: inner first equals: 1
]

{ #category : 'tests - remote collection protocol' }
PRCConnectionTest >> testRemoteCollectionInPlaceOperationsAreRefused [
	| remote |
	server dispatcher register: 'inPlaceSequence' withSessionDo: [ :ignored :session |
		session export: ( 1 to: 5 ) asArray ].
	remote := client proxyFor: ( client call: 'inPlaceSequence' with: nil timeoutMilliseconds: 3000 ).
	self should: [ remote sort: [ :a :b | a <= b ] ] raise: ShouldNotImplement.
	self should: [ remote removeAllSuchThat: [ :each | each > 3 ] ] raise: ShouldNotImplement.
	self should: [ remote replace: [ :each | each + 1 ] ] raise: ShouldNotImplement.
	self should: [ remote writeStreamDo: [ :stream | stream nextPut: 1 ] ] raise: ShouldNotImplement.
	self should: [ remote do: [ :each | each ] displayingProgress: 'working' ] raise: ShouldNotImplement
]

{ #category : 'tests' }
PRCConnectionTest >> testRemoteCollectionIterationRunsLocalBlocks [
	| numbers reference collection mapped filtered detected folded owner |
	owner := server sessions first.
	numbers := (1 to: 300) asArray.
	server dispatcher register: 'numbers' withSessionDo: [ :ignored :session |
		session export: numbers ].
	reference := client call: 'numbers' with: nil timeoutMilliseconds: 3000.
	collection := client proxyFor: reference.
	self assert: ( PRCRemoteObject localClassOf: collection ) equals: PRCRemoteCollection.
	self assert: owner exportedCount equals: 1.
	mapped := collection collect: [ :each | each * 2 ].
	self assert: mapped class equals: Array.
	self assert: mapped size equals: 300.
	self assert: (mapped at: 300) equals: 600.
	filtered := collection select: [ :each | each > 298 ].
	self assert: filtered asArray equals: #(299 300).
	self assert: (collection reject: [ :each | each > 298 ]) size equals: 298.
	detected := collection detect: [ :each | each > 295 ].
	self assert: detected equals: 296.
	folded := collection inject: 0 into: [ :acc :each | acc + each ].
	self assert: folded equals: 45150.
	self assert: (collection count: [ :each | each even ]) equals: 150.
	self assert: (collection anySatisfy: [ :each | each = 299 ]).
	self deny: (collection allSatisfy: [ :each | each > 1 ]).
	self assert: (collection noneSatisfy: [ :each | each > 300 ]).
	self assert: owner exportedCount equals: 1
]

{ #category : 'tests - remote collection protocol' }
PRCConnectionTest >> testRemoteCollectionMaterializesItsLocalSpecies [
	| array ordered |
	server dispatcher register: 'speciesArray' withSessionDo: [ :ignored :session |
		session export: ( 1 to: 5 ) asArray ].
	server dispatcher register: 'speciesOrdered' withSessionDo: [ :ignored :session |
		session export: ( 1 to: 5 ) asOrderedCollection ].
	array := client proxyFor: ( client call: 'speciesArray' with: nil timeoutMilliseconds: 3000 ).
	ordered := client proxyFor: ( client call: 'speciesOrdered' with: nil timeoutMilliseconds: 3000 ).
	self assert: array species equals: Array.
	self assert: array prcLocalCollection class equals: Array.
	self assert: ordered species equals: OrderedCollection.
	self assert: ordered prcLocalCollection class equals: OrderedCollection.
	self assert: array prcLocalCollection equals: ( 1 to: 5 ) asArray.
	self assert: ordered prcLocalCollection equals: ( 1 to: 5 ) asOrderedCollection
]

{ #category : 'tests - remote collection protocol' }
PRCConnectionTest >> testRemoteCollectionMaterializesProxyArguments [
	| array ordered |
	server dispatcher register: 'argumentArray' withSessionDo: [ :ignored :session |
		session export: ( 1 to: 3 ) asArray ].
	server dispatcher register: 'argumentOrdered' withSessionDo: [ :ignored :session |
		session export: ( 1 to: 3 ) asOrderedCollection ].
	array := client proxyFor: ( client call: 'argumentArray' with: nil timeoutMilliseconds: 3000 ).
	ordered := client proxyFor: ( client call: 'argumentOrdered' with: nil timeoutMilliseconds: 3000 ).
	"Delegated methods must receive local collections, not proxies: otherwise zipping falls back to one round trip per element."
	self deny: ( PRCRemoteObject isProxy: ( array prcMaterializedArgument: ordered ) ).
	self assert: ( array prcMaterializedArgument: ordered ) class equals: OrderedCollection.
	self assert: ( array prcMaterializedArgument: array ) class equals: Array.
	self assert: ( array prcMaterializedArgument: 5 ) equals: 5
]

{ #category : 'tests' }
PRCConnectionTest >> testRemoteCollectionNeverForwardsBlocks [
	| numbers reference collection owner |
	owner := server sessions first.
	numbers := (1 to: 5) asArray.
	server dispatcher register: 'numbers' withSessionDo: [ :ignored :session |
		session export: numbers ].
	reference := client call: 'numbers' with: nil timeoutMilliseconds: 3000.
	collection := client proxyFor: reference.
	self assert: owner exportedCount equals: 1.
	self should: [ collection sort: [ :a :b | true ] ] raise: Error.
	self should: [ collection with: collection collect: [ :each | each ] ] raise: Error.
	self assert: owner exportedCount equals: 1
]

{ #category : 'tests - remote collection protocol' }
PRCConnectionTest >> testRemoteCollectionReportsLocalProtocolSupport [
	| remote |
	server dispatcher register: 'protocolSupportSequence' withSessionDo: [ :ignored :session |
		session export: ( 1 to: 5 ) asArray ].
	remote := client proxyFor: ( client call: 'protocolSupportSequence' with: nil timeoutMilliseconds: 3000 ).
	self assert: ( remote respondsTo: #collect: ).
	self assert: ( remote respondsTo: #sorted: ).
	self assert: ( remote respondsTo: #reverse ).
	self deny: ( remote respondsTo: #sort: ).
	self deny: ( remote respondsTo: #associationsSelect: )
]

{ #category : 'tests - remote collection protocol' }
PRCConnectionTest >> testRemoteCollectionResultsMirrorTheRemoteSpecies [
	| array ordered |
	server dispatcher register: 'mirrorArray' withSessionDo: [ :ignored :session |
		session export: ( 1 to: 5 ) asArray ].
	server dispatcher register: 'mirrorOrdered' withSessionDo: [ :ignored :session |
		session export: ( 1 to: 5 ) asOrderedCollection ].
	array := client proxyFor: ( client call: 'mirrorArray' with: nil timeoutMilliseconds: 3000 ).
	ordered := client proxyFor: ( client call: 'mirrorOrdered' with: nil timeoutMilliseconds: 3000 ).
	{ array. ordered } do: [ :remote |
		| species runs |
		species := remote species.
		self assert: ( remote collect: [ :each | each * 2 ] ) class equals: species.
		self assert: ( remote select: [ :each | each odd ] ) class equals: species.
		self assert: ( remote reject: [ :each | each odd ] ) class equals: species.
		"pairsCollect: builds from an index interval locally, so it answers an Array whatever the receiver species."
		self assert: ( remote pairsCollect: [ :a :b | a + b ] ) class equals: Array.
		self assert: ( remote withIndexCollect: [ :each :index | each + index ] ) class equals: species.
		runs := remote groupByRuns: [ :each | each <= 3 ].
		self assert: runs class equals: species.
		self assert: runs first class equals: species.
		self assert: ( remote piecesCutWhere: [ :a :b | a = 2 and: [ b = 3 ] ] ) class equals: OrderedCollection.
		self assert: ( ( remote piecesCutWhere: [ :a :b | a = 2 and: [ b = 3 ] ] ) first ) class equals: species.
		self assert: ( ( remote groupedBy: [ :each | each odd ] ) values first ) class equals: species ].
	self assert: ( array collect: [ :each | each * 2 ] )
		equals: ( ( 1 to: 5 ) asArray collect: [ :each | each * 2 ] ).
	self assert: ( ordered collect: [ :each | each * 2 ] )
		equals: ( ( 1 to: 5 ) asOrderedCollection collect: [ :each | each * 2 ] )
]

{ #category : 'tests - remote collection protocol' }
PRCConnectionTest >> testRemoteCollectionUnknownBlockMessageIsRefusedLocally [
	| remote |
	server dispatcher register: 'unknownBlockSequence' withSessionDo: [ :ignored :session |
		session export: ( 1 to: 5 ) asArray ].
	remote := client proxyFor: ( client call: 'unknownBlockSequence' with: nil timeoutMilliseconds: 3000 ).
	self should: [ remote associationsSelect: [ :each | true ] ] raise: Error
]

{ #category : 'tests - remote dictionary' }
PRCConnectionTest >> testRemoteDictionaryAtIfAbsentRunsTheBlockLocally [
	| dictionary marker |
	marker := Object new.
	dictionary := self
		dictionaryProxyFor: ( Dictionary newFrom: { #a -> 1 } )
		named: 'localBlockDictionary'.
	self assert: ( dictionary at: #a ifAbsent: [ marker ] ) equals: 1.
	self assert: ( dictionary at: #b ifAbsent: [ marker ] ) == marker
]

{ #category : 'tests - remote dictionary' }
PRCConnectionTest >> testRemoteDictionaryCollectSelectRejectAnswerLocalDictionaries [
	| dictionary collected selected rejected |
	dictionary := self
		dictionaryProxyFor: ( Dictionary newFrom: { #a -> 1. #b -> 2. #c -> 3 } )
		named: 'mappingDictionary'.
	collected := dictionary collect: [ :value | value * 2 ].
	self assert: collected class equals: Dictionary.
	self assert: ( collected at: #a ) equals: 2.
	selected := dictionary select: [ :value | value odd ].
	self assert: selected class equals: Dictionary.
	self assert: selected keys asSet equals: #( #a #c ) asSet.
	rejected := dictionary reject: [ :value | value odd ].
	self assert: rejected keys asSet equals: #( #b ) asSet
]

{ #category : 'tests - remote dictionary' }
PRCConnectionTest >> testRemoteDictionaryCollections [
	| dictionary enumerated |
	dictionary := self
		dictionaryProxyFor: ( Dictionary newFrom: { #a -> 1. #b -> 2. #c -> 3 } )
		named: 'collectionsDictionary'.
	self assert: dictionary keys asSet equals: #( #a #b #c ) asSet.
	self assert: dictionary values asSortedCollection asArray equals: #( 1 2 3 ).
	self assert: ( dictionary associations detect: [ :each | each key = #b ] ) value equals: 2.
	enumerated := OrderedCollection new.
	dictionary do: [ :each | enumerated add: each ].
	self assert: enumerated asSortedCollection asArray equals: #( 1 2 3 )
]

{ #category : 'tests - remote dictionary' }
PRCConnectionTest >> testRemoteDictionaryDecodesAsDictionaryProxy [
	| dictionary |
	dictionary := self
		dictionaryProxyFor: ( Dictionary newFrom: { #a -> 1. #b -> 2 } )
		named: 'plainDictionary'.
	self assert: ( PRCRemoteObject localClassOf: dictionary ) equals: PRCRemoteDictionary.
	self assert: dictionary size equals: 2.
	self assert: ( dictionary at: #a ) equals: 1.
	self assert: ( dictionary at: #b ) equals: 2
]

{ #category : 'tests - remote dictionary' }
PRCConnectionTest >> testRemoteDictionaryEmptyIsUsable [
	| dictionary count |
	dictionary := self dictionaryProxyFor: Dictionary new named: 'emptyDictionary'.
	self assert: dictionary isEmpty.
	self deny: dictionary notEmpty.
	self assert: dictionary size equals: 0.
	self assert: dictionary keys isEmpty.
	self assert: dictionary values isEmpty.
	self assert: ( dictionary at: #missing ifAbsent: [ 42 ] ) equals: 42.
	count := 0.
	dictionary keysAndValuesDo: [ :key :value | count := count + 1 ].
	self assert: count equals: 0
]

{ #category : 'tests - remote dictionary' }
PRCConnectionTest >> testRemoteDictionaryIdentityDictionaryUsesTheSameProxy [
	| identity dictionary |
	identity := IdentityDictionary new.
	identity at: #a put: 1.
	dictionary := self dictionaryProxyFor: identity named: 'identityDictionary'.
	self assert: ( PRCRemoteObject localClassOf: dictionary ) equals: PRCRemoteDictionary.
	self assert: ( dictionary at: #a ) equals: 1
]

{ #category : 'tests - remote dictionary' }
PRCConnectionTest >> testRemoteDictionaryIndexProtocolIsNotImplemented [
	| dictionary |
	dictionary := self
		dictionaryProxyFor: ( Dictionary newFrom: { #a -> 1 } )
		named: 'unsupportedDictionary'.
	self should: [ dictionary first ] raise: ShouldNotImplement.
	self should: [ dictionary last ] raise: ShouldNotImplement.
	self should: [ dictionary reverseDo: [ :each | each ] ] raise: ShouldNotImplement.
	self should: [ dictionary with: #( 1 ) do: [ :a :b | a ] ] raise: ShouldNotImplement.
	self should: [ dictionary withIndexDo: [ :each :index | each ] ] raise: ShouldNotImplement
]

{ #category : 'tests - remote dictionary' }
PRCConnectionTest >> testRemoteDictionaryKeysAndValuesDoPagesLocally [
	| dictionary seen |
	dictionary := self
		dictionaryProxyFor: ( ( 1 to: 40 ) inject: Dictionary new into: [ :each :index |
			each at: index put: index * 2; yourself ] )
		named: 'pagedDictionary'.
	dictionary prcPageSize: 3.
	seen := OrderedCollection new.
	dictionary keysAndValuesDo: [ :key :value | seen add: key -> value ].
	self assert: seen size equals: 40.
	self assert: ( seen collect: [ :each | each key ] ) asSet size equals: 40.
	self assert: ( seen inject: 0 into: [ :sum :each | sum + each key + each value ] )
		equals: ( ( 1 to: 40 ) inject: 0 into: [ :sum :index | sum + index + ( index * 2 ) ] )
]

{ #category : 'tests - remote dictionary' }
PRCConnectionTest >> testRemoteDictionaryLargeValuesTravelAsReferences [
	| dictionary big value |
	big := String new: 300000 withAll: $x.
	dictionary := self dictionaryProxyFor: ( Dictionary newFrom: { #big -> big } ) named: 'largeDictionary'.
	value := dictionary at: #big.
	self assert: ( PRCRemoteObject localClassOf: value ) equals: PRCRemoteObject.
	self assert: value size equals: 300000
]

{ #category : 'tests - remote dictionary' }
PRCConnectionTest >> testRemoteDictionaryLookupKeepsNilDistinctFromAbsent [
	| dictionary |
	dictionary := self
		dictionaryProxyFor: ( Dictionary newFrom: { #present -> nil. #other -> 5 } )
		named: 'nilDictionary'.
	self assert: ( dictionary at: #present ifAbsent: [ 'absent' ] ) isNil.
	self assert: ( dictionary at: #missing ifAbsent: [ 'absent' ] ) equals: 'absent'.
	self assert: ( dictionary at: #present ifPresent: [ :value | 'seen' ] ) equals: 'seen'.
	self assert: ( dictionary at: #missing ifPresent: [ :value | 'seen' ] ) isNil.
	self assert: ( dictionary includesKey: #present ).
	self deny: ( dictionary includesKey: #missing ).
	self should: [ dictionary at: #missing ] raise: KeyNotFound
]

{ #category : 'tests - remote dictionary' }
PRCConnectionTest >> testRemoteDictionaryMutationRoundTrip [
	| dictionary |
	dictionary := self dictionaryProxyFor: Dictionary new named: 'mutableDictionary'.
	self assert: ( dictionary at: #a put: 10 ) equals: 10.
	self assert: ( dictionary at: #a ) equals: 10.
	self assert: ( dictionary includesKey: #a ).
	self assert: dictionary size equals: 1.
	dictionary at: #list put: #( 1 2 3 ).
	self assert: ( dictionary at: #list ) equals: #( 1 2 3 ).
	self assert: ( dictionary at: #missing ifAbsentPut: [ 7 ] ) equals: 7.
	self assert: ( dictionary at: #missing ifAbsentPut: [ 8 ] ) equals: 7.
	self assert: ( dictionary add: #c -> 3 ) key equals: #c.
	self assert: ( dictionary at: #c ) equals: 3.
	self assert: ( dictionary removeKey: #a ) equals: 10.
	self deny: ( dictionary includesKey: #a ).
	self assert: ( dictionary removeKey: #absent ifAbsent: [ 99 ] ) equals: 99
]

{ #category : 'tests - remote dictionary' }
PRCConnectionTest >> testRemoteDictionaryStillRejectsBlocksForForwardedMessages [
	| dictionary |
	dictionary := self
		dictionaryProxyFor: ( Dictionary newFrom: { #a -> 1 } )
		named: 'blockGuardDictionary'.
	"The guard is about forwarding: local entry methods such as keysAndValuesDo: run their blocks here."
	self should: [ dictionary associationsSelect: [ :each | true ] ] raise: Error.
	self assert: ( dictionary detect: [ :each | each = 1 ] ) equals: 1
]

{ #category : 'tests' }
PRCConnectionTest >> testRemoteTestExecutionRejectsInvalidTargets [
	| owner request |
	PRCTestService installOn: server dispatcher.
	owner := server sessions first.
	request := Dictionary newFrom: { 'class' -> 'PRCTestRunFixture'. 'selector' -> 'testMissing' }.
	self should: [ client call: 'Tests.run' with: request timeoutMilliseconds: 3000 ] raise: Error.
	request at: 'selector' put: 42.
	self should: [ client call: 'Tests.run' with: request timeoutMilliseconds: 3000 ] raise: Error.
	request at: 'selector' put: 'testMissing'.
	request at: 'runId' put: 42.
	self should: [ client call: 'Tests.run' with: request timeoutMilliseconds: 3000 ] raise: Error.
	self should: [ client call: 'Tests.run' with: (Dictionary newFrom: { 'class' -> 'Object' }) timeoutMilliseconds: 3000 ] raise: Error.
	self should: [ client call: 'Tests.run' with: (Dictionary newFrom: { 'class' -> 'NoSuchTest' }) timeoutMilliseconds: 3000 ] raise: Error.
	self should: [ client call: 'Tests.run' with: nil timeoutMilliseconds: 3000 ] raise: Error.
	self assert: owner exportedCount equals: 0
]

{ #category : 'tests' }
PRCConnectionTest >> testRunningCancellationDiscardsAutomaticResult [
	| entered gate call owner |
	entered := Semaphore new.
	gate := Semaphore new.
	server dispatcher register: 'cancelWhileRunning' do: [ :ignored |
		entered signal.
		gate wait.
		PRCValueTransfer on: Object new ].
	owner := server sessions first.
	call := client request: 'cancelWhileRunning' with: nil.
	[ self deny: (entered waitTimeoutMilliseconds: 3000).
		self assert: (client cancelRequest: call).
		1 to: 100 do: [ :ignored |
			(owner diagnostics at: 'canceled') >= 1 ifTrue: [
				gate signal.
				(Delay forMilliseconds: 50) wait.
				self assert: owner exportedCount equals: 0.
				self assert: client pendingCount equals: 0.
				^ self ].
			(Delay forMilliseconds: 10) wait ].
		self fail: 'Cancellation did not reach the running handler' ]
		ensure: [ gate signal ]
]

{ #category : 'Protocol (tests) - 53 selector(s)' }
PRCConnectionTest >> testScalarPagesAndBoundedIteration [
	| numbers reference collection page sum owner |
	numbers := (1 to: 300) asArray.
	server dispatcher register: 'numbers' withSessionDo: [ :ignored :session |
		session export: numbers ].
	owner := server sessions first.
	reference := client call: 'numbers' with: nil timeoutMilliseconds: 3000.
	collection := client collectionFor: reference.
	page := collection prcPageFrom: 1 count: 1000.
	self assert: (page at: 'items') size equals: 128.
	self assert: (page at: 'next') equals: 129.
	self deny: (page at: 'done').
	self assert: (collection at: 300) equals: 300.
	self assert: ((collection prcPageFrom: 301 count: 128) at: 'items') equals: #().
	self should: [ collection at: 302 ] raise: Error.
	collection prcPageSize: 64.
	sum := 0.
	collection do: [ :number | sum := sum + number ].
	self assert: sum equals: 45150.
	self assert: owner exportedCount equals: 1
]

{ #category : 'tests' }
PRCConnectionTest >> testServerExportAndReferenceBackToOwner [
	| object reference |
	object := OrderedCollection with: 'remote'.
	server dispatcher register: 'exportObject' withSessionDo: [ :ignored :session |
		session export: object ].
	server dispatcher register: 'isOriginal' do: [ :value | value == object ].
	reference := client call: 'exportObject' with: nil timeoutMilliseconds: 3000.
	self assert: (reference isKindOf: PRCReference).
	self assert: (reference metadata at: 'className') equals: 'OrderedCollection'.
	self assert: reference ownerId equals: client remoteEndpointId.
	self assert: (client call: 'isOriginal' with: reference timeoutMilliseconds: 3000)
]

{ #category : 'tests' }
PRCConnectionTest >> testSessionAwareHandlerAndReferenceRoundTrip [
	| object reference result lookup |
	object := OrderedCollection with: 'one'.
	reference := client export: object.
	self assert: (client export: object) equals: reference.
	lookup := Dictionary new.
	lookup at: reference put: 'same object'.
	self assert: (lookup at: (client export: object)) equals: 'same object'.
	self assert: client exportedCount equals: 1.
	server dispatcher register: 'roundTrip' withSessionDo: [ :parameters :session |
		self assert: session sessionId equals: client sessionId.
		self assert: parameters isArray.
		self assert: (parameters first at: 'item') ownerId equals: session remoteEndpointId.
		parameters ].
	result := client
		call: 'roundTrip'
		with: { Dictionary newFrom: { 'item' -> reference } }
		timeoutMilliseconds: 3000.
	self assert: (result first at: 'item') identicalTo: object
]

{ #category : 'tests' }
PRCConnectionTest >> testSessionCapRejectsAndThenAdmitsNextClient [
	| limited first second |
	limited := PRCServer new.
	limited maxSessions: 1.
	limited startOnPort: 0.
	first := PRCConnection connectTo: '127.0.0.1'
		port: limited port dispatcher: PRCDispatcher new.
	[ self should: [
		PRCConnection connectTo: '127.0.0.1'
			port: limited port dispatcher: PRCDispatcher new ] raise: Error.
		first close.
		1 to: 100 do: [ :ignored |
			limited sessions isEmpty ifTrue: [
				second := PRCConnection connectTo: '127.0.0.1'
					port: limited port dispatcher: PRCDispatcher new.
				[ self assert: second isRunning ] ensure: [ second close ].
				^ self ].
			(Delay forMilliseconds: 10) wait ].
		self fail: 'First session was not removed' ]
		ensure: [ first close. limited stop ]
]

{ #category : 'tests' }
PRCConnectionTest >> testSoilNeedsMatchingWireShapeFingerprint [
	"Soil frames are real instances, so they must be gated on the hello shape
	fingerprint: a mismatched fingerprint or a legacy hello without the shape
	key falls back to STON; a matching fingerprint selects Soil."

	| connection frame |
	connection := PRCConnection new.
	frame := PRCFrame new.
	connection instVarNamed: #frame put: frame.
	connection instVarNamed: #localEndpointId put: 'aaa'.
	connection instVarNamed: #remoteEndpointId put: 'bbb'.
	connection installNegotiatedCodec: ( PRCHelloMessage
		version: PRCConnection protocolVersion
		endpoint: 'bbb'
		codecNames: #( 'soil' 'ston' )
		shape: 1717 ).
	self assert: frame codec class equals: PRCStonCodec.
	connection installNegotiatedCodec: ( PRCHelloMessage fromWireMap: ( Dictionary newFrom: {
		('kind' -> 'hello').
		('version' -> PRCConnection protocolVersion).
		('endpoint' -> 'bbb').
		('codecs' -> #( 'soil' 'ston' ) ) } ) ).
	self assert: frame codec class equals: PRCStonCodec.
	connection installNegotiatedCodec: ( PRCHelloMessage
		version: PRCConnection protocolVersion
		endpoint: 'bbb'
		codecNames: #( 'soil' 'ston' )
		shape: PRCConnection wireShapeFingerprint ).
	self assert: frame codec class equals: PRCSoilCodec
]

{ #category : 'tests' }
PRCConnectionTest >> testTimeoutAndDisconnectFailPendingCalls [
	| call |
	server dispatcher register: 'slow' do: [ :ignored | (Delay forMilliseconds: 250) wait. true ].
	self should: [ client call: 'slow' with: nil timeoutMilliseconds: 10 ] raise: Error.
	self assert: client pendingCount equals: 0.
	call := client request: 'slow' with: nil.
	client close.
	self should: [ call waitForMilliseconds: 1000 ] raise: Error.
	self assert: client pendingCount equals: 0
]
