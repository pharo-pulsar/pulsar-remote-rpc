| directory port dispatcher client calls blob localObject localReference remoteReference proxy liveReference liveProxy collection item page classNames packages packageFound subclasses subclassFound classProxy classReference details methods protocols instancePage classPage source testResult testEvents testSignal testEvent debugStops debugStopSignal debugCompletions debugCompleteSignal editReference editParams editRead editResult editProxy createParams createResult removeParams createdRevision events eventSignal event handlerError boomError boomRemote |
directory := FileLocator workingDirectory.
port := (directory / 'ready.txt') readStreamDo: [ :stream | stream upToEnd asInteger ].
dispatcher := PRCDispatcher new.
dispatcher register: 'double' do: [ :number | number * 2 ].
events := OrderedCollection new.
eventSignal := Semaphore new.
testEvents := OrderedCollection new.
testSignal := Semaphore new.
debugStops := OrderedCollection new.
debugStopSignal := Semaphore new.
debugCompletions := OrderedCollection new.
debugCompleteSignal := Semaphore new.
dispatcher register: 'Methods.changed' do: [ :payload |
	events add: payload.
	eventSignal signal ].
dispatcher register: 'Tests.progress' do: [ :payload |
	testEvents add: payload.
	testSignal signal ].
dispatcher register: 'Debug.stopped' do: [ :payload |
	debugStops add: payload.
	debugStopSignal signal ].
dispatcher register: 'Debug.completed' do: [ :payload |
	debugCompletions add: payload.
	debugCompleteSignal signal ].
client := PRCConnection connectTo: '127.0.0.1' port: port dispatcher: dispatcher.
[
	blob := ByteArray new: 200000 withAll: 42.
	(client call: 'echo' with: blob timeoutMilliseconds: 3000) = blob
		ifFalse: [ Error signal: 'Large ByteArray round trip failed' ].
	calls := (1 to: 32) collect: [ :index | client request: 'echo' with: { index. 'été' } ].
	calls withIndexDo: [ :call :index |
		(call waitForMilliseconds: 3000) = { index. 'été' }
			ifFalse: [ Error signal: 'Concurrent request failed' ] ].
	(client call: 'nested' with: 21 timeoutMilliseconds: 3000) = 42
		ifFalse: [ Error signal: 'Nested callback failed' ].
	localObject := OrderedCollection with: 'local'.
	localReference := client export: localObject.
	(client call: 'echo' with: localReference timeoutMilliseconds: 3000) == localObject
		ifFalse: [ Error signal: 'Reference did not return to its owner' ].
	remoteReference := client call: 'exportObject' with: nil timeoutMilliseconds: 3000.
	(remoteReference isKindOf: PRCReference)
		ifFalse: [ Error signal: 'Remote object did not arrive as a reference' ].
	(client call: 'isOriginal' with: remoteReference timeoutMilliseconds: 3000)
		ifFalse: [ Error signal: 'Owner did not resolve its own reference' ].
	proxy := client proxyFor: remoteReference.
	(client invoke: proxy selector: #add: arguments: { 'another' } timeoutMilliseconds: 3000) = 'another'
		ifFalse: [ Error signal: 'Remote mutation failed' ].
	(client invoke: proxy selector: #size arguments: #() timeoutMilliseconds: 3000) = 2
		ifFalse: [ Error signal: 'Remote size failed' ].
	(client invoke: proxy selector: #yourself arguments: #() timeoutMilliseconds: 3000) = proxy
		ifFalse: [ Error signal: 'Remote identity changed' ].
	(client release: proxy timeoutMilliseconds: 3000) ifFalse: [ Error signal: 'Remote release failed' ].
	(client release: remoteReference timeoutMilliseconds: 3000)
		ifTrue: [ Error signal: 'Released reference still exists' ].
	client maintenanceIntervalMilliseconds: 100.
	(client call: 'shortLease' with: nil timeoutMilliseconds: 3000)
		ifFalse: [ Error signal: 'Could not configure short test lease' ].
	liveReference := client call: 'exportObject' with: nil timeoutMilliseconds: 3000.
	liveProxy := client proxyFor: liveReference.
	(Delay forMilliseconds: 2200) wait.
	(client invoke: liveProxy selector: #size arguments: #() timeoutMilliseconds: 3000) = 2
		ifFalse: [ Error signal: 'Live remote reference was not renewed' ].
	liveProxy := nil.
	liveReference := nil.
	Smalltalk garbageCollect.
	(Delay forMilliseconds: 1500) wait.
	(client call: 'exportedCount' with: nil timeoutMilliseconds: 3000) = 0
		ifFalse: [ Error signal: 'Unused remote reference was not unpinned' ].
	collection := client collectionFor:
		(client call: 'largeObjects' with: nil timeoutMilliseconds: 3000).
	collection size = 5000 ifFalse: [ Error signal: 'Remote collection size failed' ].
	(client call: 'exportedCount' with: nil timeoutMilliseconds: 3000) = 1
		ifFalse: [ Error signal: 'Collection created eager element handles' ].
	item := collection at: 2500.
	page := collection pageFrom: 2501 count: 128.
	(page at: 'items') size = 128 ifFalse: [ Error signal: 'Collection page size failed' ].
	(client call: 'exportedCount' with: nil timeoutMilliseconds: 3000) = 130
		ifFalse: [ Error signal: 'Collection exported more than the requested elements' ].
	collection release.
	(client invoke: item selector: #yourself arguments: #() timeoutMilliseconds: 3000) = item
		ifFalse: [ Error signal: 'Element escaped collection lifetime incorrectly' ].
	classNames := client collectionFor:
		(client call: 'Classes.open' with: nil timeoutMilliseconds: 3000).
	page := classNames pageFrom: 1 count: 128.
	(page at: 'items') isEmpty ifTrue: [ Error signal: 'Empty class catalog' ].
	(page at: 'items') first isString
		ifFalse: [ Error signal: 'Class catalog did not copy names' ].
	classProxy := client proxyFor:
		(client call: 'Classes.resolve' with: 'Object' timeoutMilliseconds: 3000).
	(client invoke: classProxy selector: #name arguments: #() timeoutMilliseconds: 3000) = #Object
		ifFalse: [ Error signal: 'Class resolution failed' ].
	classNames release.
	client release: classProxy timeoutMilliseconds: 3000.
	classReference := client call: 'Classes.resolve' with: 'Object' timeoutMilliseconds: 3000.
	subclasses := client collectionFor:
		(client call: 'Classes.subclasses' with: classReference timeoutMilliseconds: 3000).
	subclassFound := false.
	subclasses do: [ :name | name = 'PRCMethodCatalogService' ifTrue: [ subclassFound := true ] ].
	subclassFound ifFalse: [ Error signal: 'Direct subclass catalog failed' ].
	subclasses release.
	client release: classReference timeoutMilliseconds: 3000.
	packages := client collectionFor:
		(client call: 'Packages.open' with: nil timeoutMilliseconds: 3000).
	packageFound := false.
	packages do: [ :name | name = 'PulsarRemoteRPC' ifTrue: [ packageFound := true ] ].
	packageFound ifFalse: [ Error signal: 'Package catalog failed' ].
	packages release.
	classNames := client collectionFor: (client call: 'Classes.open' with:
		(Dictionary newFrom: { 'package' -> 'PulsarRemoteRPC' }) timeoutMilliseconds: 3000).
	(((classNames pageFrom: 1 count: 128) at: 'items') includes: 'PRCMethodCatalogService')
		ifFalse: [ Error signal: 'Package-filtered class catalog failed' ].
	classNames release.
	classReference := client call: 'Classes.resolve' with: 'PRCMethodCatalogService' timeoutMilliseconds: 3000.
	details := client call: 'Classes.details' with: classReference timeoutMilliseconds: 3000.
	((details at: 'superclass') = 'Object' and: [
		(details at: 'package') = 'PulsarRemoteRPC' and: [
		(details at: 'instanceVariables') includes: 'selectorsBlock' ] ])
		ifFalse: [ Error signal: 'Class metadata failed' ].
	(client call: 'Classes.comment' with: classReference timeoutMilliseconds: 3000)
		= PRCMethodCatalogService comment
		ifFalse: [ Error signal: 'Class comment read failed' ].
	methods := client collectionFor: (client call: 'Methods.open' with:
		(Dictionary newFrom: { 'class' -> classReference. 'side' -> 'instance' }) timeoutMilliseconds: 3000).
	instancePage := methods pageFrom: 1 count: 128.
	((instancePage at: 'items') includes: 'open:in:')
		ifFalse: [ Error signal: 'Instance method catalog failed' ].
	methods release.
	methods := client collectionFor: (client call: 'Methods.open' with:
		(Dictionary newFrom: { 'class' -> classReference. 'side' -> 'class' }) timeoutMilliseconds: 3000).
	classPage := methods pageFrom: 1 count: 128.
	((classPage at: 'items') includes: 'installOn:')
		ifFalse: [ Error signal: 'Class method catalog failed' ].
	methods release.
	protocols := client collectionFor: (client call: 'Methods.protocols' with:
		(Dictionary newFrom: { 'class' -> classReference. 'side' -> 'instance' }) timeoutMilliseconds: 3000).
	(((protocols pageFrom: 1 count: 128) at: 'items') includes: 'operations')
		ifFalse: [ Error signal: 'Method protocol catalog failed' ].
	protocols release.
	methods := client collectionFor: (client call: 'Methods.open' with:
		(Dictionary newFrom: { 'class' -> classReference. 'side' -> 'instance'. 'protocol' -> 'operations' }) timeoutMilliseconds: 3000).
	(((methods pageFrom: 1 count: 128) at: 'items') includes: 'open:in:')
		ifFalse: [ Error signal: 'Protocol-filtered method catalog failed' ].
	methods release.
	source := client call: 'Methods.source' with: (Dictionary newFrom: {
		'class' -> classReference. 'side' -> 'instance'. 'selector' -> 'source:in:' }) timeoutMilliseconds: 3000.
	(source = (PRCMethodCatalogService >> #source:in:) sourceCode)
		ifFalse: [ Error signal: 'Instance method source failed' ].
	source := client call: 'Methods.source' with: (Dictionary newFrom: {
		'class' -> classReference. 'side' -> 'class'. 'selector' -> 'installOn:' }) timeoutMilliseconds: 3000.
	(source = (PRCMethodCatalogService class >> #installOn:) sourceCode)
		ifFalse: [ Error signal: 'Class method source failed' ].
	client release: classReference timeoutMilliseconds: 3000.
	testResult := client call: 'Tests.run' with: (Dictionary newFrom: {
		'class' -> 'PRCCodecTest'. 'selector' -> 'testKnownMessagePackBytes' }) timeoutMilliseconds: 3000.
	((testResult at: 'run') = 1 and: [ (testResult at: 'passed') = 1 ])
		ifFalse: [ Error signal: 'Remote SUnit execution failed' ].
	(testSignal waitTimeoutMilliseconds: 3000)
		ifTrue: [ Error signal: 'Selected test progress missing' ].
	testEvent := testEvents removeFirst.
	((testEvent at: 'runId') = (testResult at: 'runId') and: [
		(testEvent at: 'selector') = 'testKnownMessagePackBytes' and: [
		(testEvent at: 'status') = 'passed' and: [
		(testEvent at: 'completed') = 1 and: [ (testEvent at: 'total') = 1 ] ] ] ])
		ifFalse: [ Error signal: 'Selected test progress invalid' ].
	testResult := client call: 'Tests.run' with:
		(Dictionary newFrom: { 'class' -> 'PRCTestRunFixture'. 'runId' -> 'suite-smoke' }) timeoutMilliseconds: 3000.
	((testResult at: 'run') = 3 and: [
		(testResult at: 'passed') = 1 and: [
		(testResult at: 'failures') = #('testFailure') and: [
		(testResult at: 'errors') = #('testError') and: [
		(testResult at: 'runId') = 'suite-smoke' ] ] ] ])
		ifFalse: [ Error signal: 'Remote SUnit failures and errors were not classified' ].
	3 timesRepeat: [ (testSignal waitTimeoutMilliseconds: 3000)
		ifTrue: [ Error signal: 'Suite progress missing' ] ].
	(testEvents size = 3 and: [
		((testEvents collect: [ :each | each at: 'completed' ]) asSortedCollection asArray) = #(1 2 3) ])
		ifFalse: [ Error signal: 'Suite progress counts invalid' ].
	testEvents do: [ :each |
		((each at: 'runId') = 'suite-smoke' and: [ (each at: 'total') = 3 ])
			ifFalse: [ Error signal: 'Suite progress correlation invalid' ] ].
	((testEvents detect: [ :each | (each at: 'selector') = 'testFailure' ]) at: 'status') = 'failed'
		ifFalse: [ Error signal: 'Failure progress invalid' ].
	((testEvents detect: [ :each | (each at: 'selector') = 'testError' ]) at: 'status') = 'error'
		ifFalse: [ Error signal: 'Error progress invalid' ].
	testEvents removeAll.
	[ | started stopped completed otherDispatcher otherClient otherStops otherSignal
		stackRequest stackPage frames testFrame pages frameRequest frameDetails blockArgument
		blockLocal outerLocal methodFrame methodDetails methodLocal largeBytes baselineExports |
		started := client call: 'Debug.startTest' with: (Dictionary newFrom: {
			'class' -> 'PRCTestRunFixture'. 'selector' -> 'testError' }) timeoutMilliseconds: 3000.
		(debugStopSignal waitTimeoutMilliseconds: 3000)
			ifTrue: [ Error signal: 'Live debug stop missing' ].
		stopped := debugStops removeFirst.
		((stopped at: 'runId') = (started at: 'runId') and: [
			(stopped at: 'reason') = 'error' and: [
			(stopped at: 'selector') = 'testError' ] ])
			ifFalse: [ Error signal: 'Invalid live debug stop' ].
		(client call: 'debugActiveCount' with: nil timeoutMilliseconds: 3000) = 1
			ifFalse: [ Error signal: 'Debug stop was not retained' ].
		stackRequest := Dictionary newFrom: {
			'stopId' -> (stopped at: 'stopId'). 'start' -> 1. 'count' -> 2 }.
		stackPage := client call: 'Debug.stack' with: (Dictionary newFrom: {
			'stopId' -> (stopped at: 'stopId'). 'start' -> 1. 'count' -> 10000 })
			timeoutMilliseconds: 3000.
		(stackPage at: 'items') size <= 32
			ifFalse: [ Error signal: 'Debug stack page exceeded the frame limit' ].
		frames := OrderedCollection new.
		pages := 0.
		[ stackPage := client call: 'Debug.stack' with: stackRequest timeoutMilliseconds: 3000.
			pages := pages + 1.
			(pages <= 256 and: [ (stackPage at: 'truncated') not ])
				ifFalse: [ Error signal: 'Debug stack was truncated or did not terminate' ].
			((stackPage at: 'stopId') = (stopped at: 'stopId') and: [
				(stackPage at: 'start') = (stackRequest at: 'start') ])
				ifFalse: [ Error signal: 'Debug stack page does not match request' ].
			(stackPage at: 'items') do: [ :frame |
				(frame at: 'index') = (frames size + 1)
					ifFalse: [ Error signal: 'Debug stack index is not consecutive' ].
				frames add: frame ].
			(stackPage at: 'items') size <= 2
				ifFalse: [ Error signal: 'Debug stack page exceeded the requested size' ].
			(stackPage at: 'next') = (frames size + 1)
				ifFalse: [ Error signal: 'Debug stack cursor is incorrect' ].
			(stackPage at: 'done') ] whileFalse: [
			stackRequest at: 'start' put: (stackPage at: 'next') ].
		frames size >= 3 ifFalse: [ Error signal: 'Debug stack is too short' ].
		testFrame := frames detect: [ :frame |
			(frame at: 'class') = 'PRCTestRunFixture' and: [
				(frame at: 'selector') = 'testError' ] ] ifNone: [ nil ].
		(testFrame notNil and: [
			(testFrame at: 'side') = 'instance' and: [
			(testFrame at: 'sourceStart') isInteger and: [
			(testFrame at: 'sourceEnd') >= (testFrame at: 'sourceStart') and: [
			(testFrame at: 'line') = 6 ] ] ] ])
			ifFalse: [ Error signal: 'Debug stack lost the test source location' ].
		(testFrame at: 'block')
			ifFalse: [ Error signal: 'Debug stack lost the block frame' ].
		baselineExports := client call: 'exportedCount' with: nil timeoutMilliseconds: 3000.
		frameRequest := Dictionary newFrom: {
			'stopId' -> (stopped at: 'stopId'). 'index' -> (testFrame at: 'index') }.
		frameDetails := client call: 'Debug.frame' with: frameRequest timeoutMilliseconds: 3000.
		((frameDetails at: 'stopId') = (stopped at: 'stopId') and: [
			(frameDetails at: 'index') = (testFrame at: 'index') and: [
			((frameDetails at: 'receiver') isKindOf: PRCReference) and: [
			(frameDetails at: 'variablesTruncated') not ] ] ])
			ifFalse: [ Error signal: 'Debug frame identity or receiver invalid' ].
		(frameDetails at: 'arguments') size = 1
			ifFalse: [ Error signal: 'Block argument missing' ].
		blockArgument := (frameDetails at: 'arguments') first.
		((blockArgument at: 'name') = 'blockArgument' and: [
			(blockArgument at: 'value') = 41 ])
			ifFalse: [ Error signal: 'Block argument name or value invalid' ].
		blockLocal := (frameDetails at: 'temporaries')
			detect: [ :each | (each at: 'name') = 'blockLocal' ]
			ifNone: [ Error signal: 'Block local missing' ].
		outerLocal := (frameDetails at: 'temporaries')
			detect: [ :each | (each at: 'name') = 'outerLocal' ]
			ifNone: [ Error signal: 'Enclosing local missing' ].
		((blockLocal at: 'scope') = 'local' and: [
			(blockLocal at: 'available') and: [
			((blockLocal at: 'value') isKindOf: PRCReference) and: [
			((blockLocal at: 'value') metadata at: 'className') = 'ByteArray' ] ] ])
			ifFalse: [ Error signal: 'Block local was not leased' ].
		((outerLocal at: 'scope') = 'enclosing' and: [
			(outerLocal at: 'available') and: [
			((outerLocal at: 'value') isKindOf: PRCReference) ] ])
			ifFalse: [ Error signal: 'Enclosing local was not leased' ].
		largeBytes := client collectionFor: (blockLocal at: 'value').
		(((largeBytes pageFrom: 1 count: 3) at: 'items') = #(7 7 7))
			ifFalse: [ Error signal: 'Large frame value could not be paged' ].
		largeBytes release.
		methodFrame := frames detect: [ :each |
			(each at: 'class') = 'PRCTestRunFixture' and: [
				(each at: 'selector') = 'testError' and: [
					(each at: 'block') not ] ] ]
			ifNone: [ Error signal: 'Debug method frame missing' ].
		frameRequest at: 'index' put: (methodFrame at: 'index').
		methodDetails := client call: 'Debug.frame' with: frameRequest timeoutMilliseconds: 3000.
		(methodDetails at: 'arguments') isEmpty
			ifFalse: [ Error signal: 'Method frame unexpectedly has arguments' ].
		methodLocal := (methodDetails at: 'temporaries')
			detect: [ :each | (each at: 'name') = 'outerLocal' ]
			ifNone: [ Error signal: 'Method local missing' ].
		((methodLocal at: 'scope') = 'local' and: [
			((methodLocal at: 'value') identifier) = ((outerLocal at: 'value') identifier) ])
			ifFalse: [ Error signal: 'Block and method frame disagree on enclosing value' ].
		client release: (frameDetails at: 'receiver') timeoutMilliseconds: 3000.
		client release: (outerLocal at: 'value') timeoutMilliseconds: 3000.
		(client call: 'exportedCount' with: nil timeoutMilliseconds: 3000) = baselineExports
			ifFalse: [ Error signal: 'Debug frame value references were not released' ].
		frameRequest at: 'index' put: 512.
		[ client call: 'Debug.frame' with: frameRequest timeoutMilliseconds: 3000.
			Error signal: 'Missing debug frame was readable' ]
			on: Error do: [ :error |
				(error messageText = 'Missing debug frame was readable')
					ifTrue: [ error pass ] ].
		frameRequest at: 'index' put: (testFrame at: 'index').
		otherDispatcher := PRCDispatcher new.
		otherStops := OrderedCollection new.
		otherSignal := Semaphore new.
		otherDispatcher register: 'Debug.stopped' do: [ :event |
			otherStops add: event.
			otherSignal signal ].
		otherClient := PRCConnection connectTo: '127.0.0.1' port: port dispatcher: otherDispatcher.
		[ 
			[ otherClient call: 'Debug.frame' with: frameRequest timeoutMilliseconds: 3000.
				Error signal: 'Other session read a debug frame' ]
				on: Error do: [ :error |
					(error messageText = 'Other session read a debug frame')
						ifTrue: [ error pass ] ].
			[ otherClient call: 'Debug.stack' with: stackRequest timeoutMilliseconds: 3000.
				Error signal: 'Other session read a debug stack' ]
				on: Error do: [ :error |
					(error messageText = 'Other session read a debug stack')
						ifTrue: [ error pass ] ].
			[ otherClient call: 'Debug.release' with: (stopped at: 'stopId') timeoutMilliseconds: 3000.
				Error signal: 'Other session released a debug stop' ]
				on: Error do: [ :error |
					(error messageText = 'Other session released a debug stop')
						ifTrue: [ error pass ] ].
			(client call: 'Debug.release' with: (stopped at: 'stopId') timeoutMilliseconds: 3000)
				ifFalse: [ Error signal: 'Debug release failed' ].
			[ client call: 'Debug.frame' with: frameRequest timeoutMilliseconds: 3000.
				Error signal: 'Released debug frame remained readable' ]
				on: Error do: [ :error |
					(error messageText = 'Released debug frame remained readable')
						ifTrue: [ error pass ] ].
			[ client call: 'Debug.stack' with: stackRequest timeoutMilliseconds: 3000.
				Error signal: 'Released debug stack remained readable' ]
				on: Error do: [ :error |
					(error messageText = 'Released debug stack remained readable')
						ifTrue: [ error pass ] ].
			(debugCompleteSignal waitTimeoutMilliseconds: 3000)
				ifTrue: [ Error signal: 'Debug completion missing' ].
			completed := debugCompletions removeFirst.
			((completed at: 'runId') = (started at: 'runId') and: [
				(completed at: 'errors') = 1 ])
				ifFalse: [ Error signal: 'Debug completion invalid' ].
			(client call: 'debugActiveCount' with: nil timeoutMilliseconds: 3000) = 0
				ifFalse: [ Error signal: 'Debug stop leaked after release' ].
			otherClient call: 'Debug.startTest' with: (Dictionary newFrom: {
				'class' -> 'PRCTestRunFixture'. 'selector' -> 'testFailure' }) timeoutMilliseconds: 3000.
			(otherSignal waitTimeoutMilliseconds: 3000)
				ifTrue: [ Error signal: 'Second debug stop missing' ].
			(otherStops removeFirst at: 'reason') = 'failure'
				ifFalse: [ Error signal: 'Failure debug stop invalid' ].
			(client call: 'debugActiveCount' with: nil timeoutMilliseconds: 3000) = 1
				ifFalse: [ Error signal: 'Second debug stop not retained' ].
			otherClient close.
			(Delay forMilliseconds: 100) wait.
			(client call: 'debugActiveCount' with: nil timeoutMilliseconds: 3000) = 0
				ifFalse: [ Error signal: 'Disconnected debug stop leaked' ].
			client call: 'shortDebugPause' with: nil timeoutMilliseconds: 3000.
			started := client call: 'Debug.startTest' with: (Dictionary newFrom: {
				'class' -> 'PRCTestRunFixture'. 'selector' -> 'testError' }) timeoutMilliseconds: 3000.
			(debugStopSignal waitTimeoutMilliseconds: 3000)
				ifTrue: [ Error signal: 'Expiring debug stop missing' ].
			stopped := debugStops removeFirst.
			(debugCompleteSignal waitTimeoutMilliseconds: 3000)
				ifTrue: [ Error signal: 'Timed debug completion missing' ].
			completed := debugCompletions removeFirst.
			((completed at: 'runId') = (started at: 'runId') and: [
				(completed at: 'errors') = 1 ])
				ifFalse: [ Error signal: 'Timed debug completion invalid' ].
			(client call: 'debugActiveCount' with: nil timeoutMilliseconds: 3000) = 0
				ifFalse: [ Error signal: 'Expired debug stop leaked' ].
			stackRequest at: 'stopId' put: (stopped at: 'stopId').
			frameRequest at: 'stopId' put: (stopped at: 'stopId').
			[ client call: 'Debug.frame' with: frameRequest timeoutMilliseconds: 3000.
				Error signal: 'Expired debug frame remained readable' ]
				on: Error do: [ :error |
					(error messageText = 'Expired debug frame remained readable')
						ifTrue: [ error pass ] ].
			[ client call: 'Debug.stack' with: stackRequest timeoutMilliseconds: 3000.
				Error signal: 'Expired debug stack remained readable' ]
				on: Error do: [ :error |
					(error messageText = 'Expired debug stack remained readable')
						ifTrue: [ error pass ] ]
		] ensure: [ otherClient close ]
	] value.
	[ | packageNames classNamesForPackage fixture testClass fixtureProtocols fixtureMethods
	    methodParams initialRead compileResult createRequest created testRequest runResult
	    restoredRead removeRequest progress expectedStatus packageSeen |
		packageNames := client collectionFor:
			(client call: 'Packages.open' with: nil timeoutMilliseconds: 3000).
		packageSeen := false.
		packageNames do: [ :name |
			name = 'PulsarRemoteRPC-Tests' ifTrue: [ packageSeen := true ] ].
		packageSeen ifFalse: [ Error signal: 'Workflow package browse failed' ].
		packageNames release.
		classNamesForPackage := client collectionFor: (client call: 'Classes.open' with:
			(Dictionary newFrom: { 'package' -> 'PulsarRemoteRPC-Tests' }) timeoutMilliseconds: 3000).
		(((classNamesForPackage pageFrom: 1 count: 128) at: 'items') includes: 'PRCEditFixture')
			ifFalse: [ Error signal: 'Workflow class browse failed' ].
		classNamesForPackage release.
		fixture := client call: 'Classes.resolve' with: 'PRCEditFixture' timeoutMilliseconds: 3000.
		fixtureProtocols := client collectionFor: (client call: 'Methods.protocols' with:
			(Dictionary newFrom: { 'class' -> fixture. 'side' -> 'instance' }) timeoutMilliseconds: 3000).
		(((fixtureProtocols pageFrom: 1 count: 128) at: 'items') includes: 'examples')
			ifFalse: [ Error signal: 'Workflow protocol browse failed' ].
		fixtureProtocols release.
		fixtureMethods := client collectionFor: (client call: 'Methods.open' with:
			(Dictionary newFrom: { 'class' -> fixture. 'side' -> 'instance'.
				'protocol' -> 'examples' }) timeoutMilliseconds: 3000).
		(((fixtureMethods pageFrom: 1 count: 128) at: 'items') includes: 'value')
			ifFalse: [ Error signal: 'Workflow method browse failed' ].
		fixtureMethods release.
		methodParams := Dictionary newFrom: {
			'class' -> fixture. 'side' -> 'instance'. 'selector' -> 'value' }.
		initialRead := client call: 'Methods.read' with: methodParams timeoutMilliseconds: 3000.
		testClass := client call: 'Classes.resolve' with: 'PRCTestRunFixture' timeoutMilliseconds: 3000.
		createRequest := Dictionary newFrom: {
			'class' -> testClass. 'side' -> 'instance'. 'protocol' -> 'tests'.
			'source' -> 'testRemoteValue self assert: PRCEditFixture new value equals: 1' }.
		created := client call: 'Methods.create' with: createRequest timeoutMilliseconds: 3000.
		(created at: 'ok') ifFalse: [ Error signal: 'Workflow test creation failed' ].
		testRequest := Dictionary newFrom: {
			'class' -> 'PRCTestRunFixture'. 'selector' -> 'testRemoteValue' }.
		{ { 'before-edit'. 'passed'. 1 }. { 'after-edit'. 'failed'. 0 }.
		  { 'restored'. 'passed'. 1 } } withIndexDo: [ :scenario :index |
			index = 2 ifTrue: [
				methodParams at: 'expectedRevision' put: (initialRead at: 'revision').
				methodParams at: 'source' put: 'value ^ 7'.
				compileResult := client call: 'Methods.compile' with: methodParams timeoutMilliseconds: 3000.
				(compileResult at: 'ok') ifFalse: [ Error signal: 'Workflow edit failed' ] ].
			index = 3 ifTrue: [
				restoredRead := client call: 'Methods.read' with: methodParams timeoutMilliseconds: 3000.
				methodParams at: 'expectedRevision' put: (restoredRead at: 'revision').
				methodParams at: 'source' put: (initialRead at: 'source').
				compileResult := client call: 'Methods.compile' with: methodParams timeoutMilliseconds: 3000.
				(compileResult at: 'ok') ifFalse: [ Error signal: 'Workflow restore failed' ] ].
			testRequest at: 'runId' put: (scenario first).
			runResult := client call: 'Tests.run' with: testRequest timeoutMilliseconds: 3000.
			expectedStatus := scenario second.
			((runResult at: 'run') = 1 and: [
				(runResult at: 'passed') = scenario third and: [
				(runResult at: 'failures') = (index = 2
					ifTrue: [ #('testRemoteValue') ] ifFalse: [ #() ]) ] ])
				ifFalse: [ Error signal: 'Workflow test result failed' ].
			(testSignal waitTimeoutMilliseconds: 3000)
				ifTrue: [ Error signal: 'Workflow test progress missing' ].
			progress := testEvents removeFirst.
			((progress at: 'runId') = (scenario first) and: [
				(progress at: 'status') = expectedStatus ])
				ifFalse: [ Error signal: 'Workflow test progress invalid' ] ].
		removeRequest := Dictionary newFrom: {
			'class' -> testClass. 'side' -> 'instance'. 'selector' -> 'testRemoteValue'.
			'expectedRevision' -> (created at: 'revision') }.
		((client call: 'Methods.remove' with: removeRequest timeoutMilliseconds: 3000) at: 'ok')
			ifFalse: [ Error signal: 'Workflow test cleanup failed' ].
		(client release: fixture timeoutMilliseconds: 3000)
			ifFalse: [ Error signal: 'Workflow class release failed' ].
		(client release: testClass timeoutMilliseconds: 3000)
			ifFalse: [ Error signal: 'Workflow test class release failed' ]
	] value.
	(client call: 'Methods.subscribe' with: nil timeoutMilliseconds: 3000)
		ifFalse: [ Error signal: 'Method subscription failed' ].
	client call: 'touchLocalMethod' with: nil timeoutMilliseconds: 3000.
	(eventSignal waitTimeoutMilliseconds: 3000)
		ifTrue: [ Error signal: 'Local method change notification missing' ].
	event := events removeFirst.
	((event at: 'className') = 'PRCEditFixture' and: [
		(event at: 'side') = 'instance' and: [
		(event at: 'selector') = 'value' and: [ (event at: 'change') = 'modified' ] ] ])
		ifFalse: [ Error signal: 'Invalid local change notification' ].
	client call: 'restoreLocalMethod' with: nil timeoutMilliseconds: 3000.
	(eventSignal waitTimeoutMilliseconds: 3000)
		ifTrue: [ Error signal: 'Local method restore notification missing' ].
	events removeFirst.
	editReference := client call: 'Classes.resolve' with: 'PRCEditFixture' timeoutMilliseconds: 3000.
	editProxy := client proxyFor: editReference.
	editParams := Dictionary newFrom: {
		'class' -> editReference. 'side' -> 'class'. 'selector' -> 'answer' }.
	editRead := client call: 'Methods.read' with: editParams timeoutMilliseconds: 3000.
	editParams at: 'expectedRevision' put: (editRead at: 'revision').
	editParams at: 'source' put: 'answer ^ 24'.
	editResult := client call: 'Methods.compile' with: editParams timeoutMilliseconds: 3000.
	(editResult at: 'ok') ifFalse: [ Error signal: 'Remote compile failed' ].
	(eventSignal waitTimeoutMilliseconds: 3000)
		ifTrue: [ Error signal: 'Remote compile notification missing' ].
	event := events removeFirst.
	(event at: 'change') = 'modified' ifFalse: [ Error signal: 'Invalid compile notification' ].
	(client invoke: editProxy selector: #answer arguments: #() timeoutMilliseconds: 3000) = 24
		ifFalse: [ Error signal: 'Remote compile did not change method behavior' ].
	editParams at: 'source' put: 'answer ^ 99'.
	editResult := client call: 'Methods.compile' with: editParams timeoutMilliseconds: 3000.
	(editResult at: 'code') = 'Conflict'
		ifFalse: [ Error signal: 'Stale revision did not conflict' ].
	editParams at: 'expectedRevision' put: ((client call: 'Methods.read' with: editParams timeoutMilliseconds: 3000) at: 'revision').
	editParams at: 'source' put: (editRead at: 'source').
	editResult := client call: 'Methods.compile' with: editParams timeoutMilliseconds: 3000.
	(editResult at: 'ok') ifFalse: [ Error signal: 'Could not restore compiled method' ].
	(eventSignal waitTimeoutMilliseconds: 3000)
		ifTrue: [ Error signal: 'Remote restore notification missing' ].
	events removeFirst.
	(client invoke: editProxy selector: #answer arguments: #() timeoutMilliseconds: 3000) = 2
		ifFalse: [ Error signal: 'Method restore failed' ].
	createParams := Dictionary newFrom: {
		'class' -> editReference. 'side' -> 'class'. 'protocol' -> 'remote-examples'.
		'source' -> 'remoteClassCreated ^ 31' }.
	createResult := client call: 'Methods.create' with: createParams timeoutMilliseconds: 3000.
	(createResult at: 'ok') ifFalse: [ Error signal: 'Remote method creation failed' ].
	createdRevision := createResult at: 'revision'.
	(eventSignal waitTimeoutMilliseconds: 3000)
		ifTrue: [ Error signal: 'Remote creation notification missing' ].
	event := events removeFirst.
	(event at: 'change') = 'added' ifFalse: [ Error signal: 'Invalid creation notification' ].
	(client invoke: editProxy selector: #remoteClassCreated arguments: #() timeoutMilliseconds: 3000) = 31
		ifFalse: [ Error signal: 'New remote method failed' ].
	createParams at: 'source' put: 'remoteClassCreated ^ 99'.
	createResult := client call: 'Methods.create' with: createParams timeoutMilliseconds: 3000.
	(createResult at: 'code') = 'AlreadyExists'
		ifFalse: [ Error signal: 'Duplicate remote method was not rejected' ].
	removeParams := Dictionary newFrom: {
		'class' -> editReference. 'side' -> 'class'. 'selector' -> 'remoteClassCreated'.
		'expectedRevision' -> createdRevision }.
	((client call: 'Methods.remove' with: removeParams timeoutMilliseconds: 3000) at: 'ok')
		ifFalse: [ Error signal: 'Could not remove remote method' ].
	(eventSignal waitTimeoutMilliseconds: 3000)
		ifTrue: [ Error signal: 'Remote removal notification missing' ].
	event := events removeFirst.
	(event at: 'change') = 'removed' ifFalse: [ Error signal: 'Invalid removal notification' ].
	methods := client collectionFor: (client call: 'Methods.open' with:
		(Dictionary newFrom: { 'class' -> editReference. 'side' -> 'class' }) timeoutMilliseconds: 3000).
	(((methods pageFrom: 1 count: 128) at: 'items') includes: 'remoteClassCreated')
		ifTrue: [ Error signal: 'Created method survived removal' ].
	methods release.
	client release: editProxy timeoutMilliseconds: 3000.
	(client call: 'Methods.unsubscribe' with: nil timeoutMilliseconds: 3000)
		ifFalse: [ Error signal: 'Method unsubscribe failed' ].
handlerError := [ client call: 'fail' with: 1 timeoutMilliseconds: 3000 ]
	on: PRCRemoteError
	do: [ :error | error ].
handlerError class = PRCRemoteError
	ifFalse: [ Error signal: 'Handler failure was not reported as PRCRemoteError' ].
handlerError code = 'HandlerError'
	ifFalse: [ Error signal: 'Unexpected handler error code: ' , handlerError code printString ].
(handlerError messageText includesSubstring: 'intentional failure')
	ifFalse: [ Error signal: 'Handler failure message lost: ' , handlerError messageText ].
boomError := [ client call: 'boom' with: 1 timeoutMilliseconds: 3000 ]
	on: PRCRemoteError
	do: [ :error | error ].
boomError class = PRCRemoteError
	ifFalse: [ Error signal: 'MNU handler failure was not reported as PRCRemoteError' ].
boomRemote := boomError remoteError.
boomRemote class = MessageNotUnderstood
	ifFalse: [ Error signal: 'remoteError did not answer the real exception: ' , boomRemote class name ].
(boomRemote messageText includesSubstring: 'MessageNotUnderstood')
	ifFalse: [ Error signal: 'remoteError lost the exception message: ' , boomRemote messageText ].
boomError remoteError == boomRemote
	ifFalse: [ Error signal: 'remoteError is not memoized' ].
handlerError := [ client call: 'nilFail' with: 1 timeoutMilliseconds: 3000 ]
	on: PRCRemoteError
	do: [ :error | error ].
handlerError class = PRCRemoteError
	ifFalse: [ Error signal: 'Nil-message handler failure did not fail the call' ].
boomError := [ client call: 'boom' with: 1 timeoutMilliseconds: 3000 ]
	on: PRCRemoteError
	do: [ :error | error ].
boomError remoteError class = MessageNotUnderstood
	ifFalse: [ Error signal: 'Second handler failure lost the real exception' ].
	Transcript show: 'Two-image RPC smoke passed'; cr.
] ensure: [
	client close.
	(directory / 'stop.txt') writeStreamDo: [ :stream | stream nextPutAll: 'stop' ] ].
