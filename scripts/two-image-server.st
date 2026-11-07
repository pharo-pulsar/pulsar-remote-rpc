| server directory remoteObject largeObjects debugService crashedSession |
directory := FileLocator workingDirectory.
remoteObject := OrderedCollection with: 'remote'.
largeObjects := (1 to: 5000) collect: [ :ignored | Object new ].
server := PRCServer new.
PRCClassCatalogService installOn: server dispatcher.
PRCMethodCatalogService installOn: server dispatcher.
PRCMethodChangeService installOn: server dispatcher.
PRCTestService installOn: server dispatcher.
debugService := PRCDebugService installOn: server dispatcher.
PRCTestRunFixture compile: 'testPass self assert: true' classified: #tests.
PRCTestRunFixture compile: 'testFailure self assert: false' classified: #tests.
PRCTestRunFixture compile: 'testError
	| outerLocal |
	outerLocal := OrderedCollection with: ''outer''.
	[ :blockArgument | | blockLocal |
		blockLocal := ByteArray new: 300000 withAll: 7.
		self error: ''fixture error'' ] value: 41' classified: #tests.
server dispatcher
	register: 'echo' do: [ :value | value ];
	register: 'exportObject' withSessionDo: [ :ignored :session |
		session export: remoteObject ];
	register: 'largeObjects' withSessionDo: [ :ignored :session |
		session export: largeObjects ];
	register: 'shortLease' withSessionDo: [ :ignored :session |
		session leaseMilliseconds: 800.
		session maintenanceIntervalMilliseconds: 100.
		true ];
	register: 'exportedCount' withSessionDo: [ :ignored :session |
		session exportedCount ];
	register: 'recordCrashSession' withSessionDo: [ :ignored :session |
		crashedSession := session. true ];
	register: 'crashExportedCount' do: [ :ignored | crashedSession exportedCount ];
	register: 'collectReferences' withSessionDo: [ :ignored :session |
		Smalltalk garbageCollect.
		session flushCollectedReferences.
		session exportedCount ];
	register: 'debugActiveCount' do: [ :ignored | debugService activeCount ];
	register: 'shortDebugPause' do: [ :ignored |
		debugService pauseMilliseconds: 100.
		true ];
	register: 'touchLocalMethod' do: [ :ignored |
		PRCEditFixture compile: 'value ^ 7' classified: #examples.
		true ];
	register: 'restoreLocalMethod' do: [ :ignored |
		PRCEditFixture compile: 'value ^ 1' classified: #examples.
		true ];
	register: 'isOriginal' do: [ :value | value == remoteObject ];
	register: 'nested' withSessionDo: [ :value :session |
		session call: 'double' with: value timeoutMilliseconds: 3000 ];
	register: 'fail' do: [ :ignored | Error signal: 'intentional failure' ];
	register: 'boom' do: [ :ignored | nil foo ];
	register: 'nilFail' do: [ :ignored | Error signal: nil ].
server startOnPort: 0.
(directory / 'ready.txt') writeStreamDo: [ :stream | stream nextPutAll: server port asString ].
[ (directory / 'stop.txt') exists ] whileFalse: [ (Delay forMilliseconds: 50) wait ].
server stop.
#(testPass testFailure testError) do: [ :selector |
	PRCTestRunFixture removeSelector: selector ].
