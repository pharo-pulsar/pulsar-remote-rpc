"
Focused Hermes command tests using an isolated command class name and loopback RPC. They check installation, dependency validation, execution, caching and lifecycle without native UI.
"
Class {
	#name : 'PRCRemoteCommandTest',
	#superclass : 'TestCase',
	#instVars : [
		'server',
		'client',
		'fixtureClass',
		'installations'
	],
	#category : 'PulsarRemoteRPC-Tests',
	#package : 'PulsarRemoteRPC-Tests'
}

{ #category : 'helpers' }
PRCRemoteCommandTest >> assertInteractiveDebuggingFor: modeSymbol terminate: terminationBoolean [
	| command arrived finished session result failure |

	command := self command: { modeSymbol }.
	command ensureInstalled.
	arrived := Semaphore new.
	finished := Semaphore new.
	client autoDebugFailures: true.
	client onDebugStarted: [ :started |
		session := started.
		arrived signal ].
	[
		[
			[ result := command remoteExecute ]
				on: Error do: [ :e | failure := e ]
		] ensure: [ finished signal ]
	] fork.
	[
		self deny: (arrived waitTimeoutMilliseconds: 5000).
		self assert: session isLive.
		self assert: client timeoutScheduler size equals: 0.
		self assert: (finished waitTimeoutMilliseconds: 30).
		terminationBoolean
			ifTrue: [ session terminate ]
			ifFalse: [ session returnExpression: '42' from: session frames first ].
		self deny: (finished waitTimeoutMilliseconds: 5000).
		terminationBoolean
			ifTrue: [
				self assert: (failure isKindOf: PRCRemoteError).
				self assert: failure code equals: 'DebugTerminated' ]
			ifFalse: [
				self assert: failure isNil.
				self assert: result equals: 42 ].
		self deny: session isLive
	] ensure: [
		session ifNotNil: [ session isLive ifTrue: [ session terminate ] ].
		client close.
		finished waitTimeoutMilliseconds: 5000 ]
]

{ #category : 'helpers' }
PRCRemoteCommandTest >> command: anArray [

	^ (fixtureClass on: client)
		populateWith: anArray;
		yourself
]

{ #category : 'helpers' }
PRCRemoteCommandTest >> executionParametersFor: argumentsArray [
	| reference |

	reference := client referenceFor: (client ensureCommandInstalled: fixtureClass).
	^ Dictionary newFrom: {
		'receiver' -> reference.
		'arguments' -> (argumentsArray collect: [ :each |
			PRCValueTransfer on: each copyContainers: true ]) }
]

{ #category : 'helpers' }
PRCRemoteCommandTest >> package [

	^ HEPackage readFrom: (HEBinaryReader new
		stream: (PRCCommandExporter export: fixtureClass) readStream)
]

{ #category : 'helpers' }
PRCRemoteCommandTest >> parameters [
	| bytes |

	bytes := PRCCommandExporter export: fixtureClass.
	^ Dictionary newFrom: {
		'name' -> fixtureClass name asString.
		'bytes' -> bytes.
		'wordSize' -> Smalltalk wordSize.
		'pharoMajor' -> SystemVersion current major.
		'baseSlots' -> PRCRemoteCommand allInstVarNames asArray }
]

{ #category : 'running' }
PRCRemoteCommandTest >> setUp [

	super setUp.
	fixtureClass := PRCCommandFixture.
	installations := 0.
	server := PRCServer new startOnPort: 0.
	client := PRCConnection connectTo: '127.0.0.1'
		port: server port dispatcher: PRCDispatcher new.
	client autoDebugFailures: false.
	client prefetchEnabled: false.
	server dispatcher register: 'Command.install'
		withSessionDo: [ :parameters :session |
			installations := installations + 1.
			PRCObjectService
				resultFor: (PRCCommandService install: parameters in: session)
				in: session ]
]

{ #category : 'running' }
PRCRemoteCommandTest >> tearDown [

	[ client ifNotNil: [ client close ] ] ensure: [
		[ server ifNotNil: [ server stop ] ] ensure: [
			super tearDown ] ]
]

{ #category : 'tests' }
PRCRemoteCommandTest >> testAnonymousClassFacadesAreNotMergedByName [
	| first second result firstTarget secondTarget |

	first := client ensureCommandInstalled: PRCCommandFixture.
	second := client ensureCommandInstalled: PulsarPlaygroundCommand.
	self deny: first prcReference identifier equals: second prcReference identifier.
	self assert: first name equals: second name.
	firstTarget := server sessions anyOne commandClassNamed: #PRCCommandFixture.
	secondTarget := server sessions anyOne commandClassNamed: #PulsarPlaygroundCommand.
	self assert: firstTarget isAnonymous.
	self assert: secondTarget isAnonymous.
	result := (self command: #(self)) remoteExecute.
	self assert: result class prcReference identifier
		equals: first prcReference identifier.
	self deny: first class prcReference identifier
		equals: second class prcReference identifier
]

{ #category : 'tests' }
PRCRemoteCommandTest >> testAnonymousClassesAreCollectedAfterClose [
	| weak owner |

	(self command: #(sum 20 22)) remoteExecute.
	owner := server sessions anyOne.
	weak := WeakArray with: (owner commandClassNamed: fixtureClass name).
	client close.
	self waitUntil: [
		((PRCConnection slotNamed: #commandClasses) read: owner) isEmpty ].
	self waitUntil: [
		Smalltalk garbageCollect.
		weak first isNil ]
]

{ #category : 'tests' }
PRCRemoteCommandTest >> testBulkExecutionDoesNotStartDebugging [
	| session failure |

	client autoDebugFailures: true.
	client onDebugStarted: [ :started | session := started ].
	[
		failure := [ (self command: #(bulkFail)) remoteExecute ]
			on: PRCRemoteError do: [ :e | e ].
		self assert: (failure isKindOf: PRCRemoteError).
		self assert: (failure messageText includesSubstring: 'Expected command failure').
		self assert: session isNil.
		self assert: client remoteDebugSessions isEmpty
	] ensure: [
		session ifNotNil: [ session isLive ifTrue: [ session terminate ] ] ]
]

{ #category : 'tests' }
PRCRemoteCommandTest >> testClassInitializationRejectedBeforeClassCreation [
	| package initializer |

	package := self package.
	initializer := HEMethod for: (PRCCommandFixture methodDictionary at: #sumInputs).
	initializer name: #initialize.
	package classes first classSideMethods: { initializer }.
	self should: [
		PRCCommandInstaller new installCommandPackage: package named: fixtureClass name
	] raise: Error.
	self assert: (Smalltalk globals at: fixtureClass name) identicalTo: fixtureClass
]

{ #category : 'tests' }
PRCRemoteCommandTest >> testCleanBlocksAreRebuilt [

	self assert: (self command: #(clean)) remoteExecute equals: 9
]

{ #category : 'tests' }
PRCRemoteCommandTest >> testClientOwnedInputReturnsOriginalObject [
	| input result |

	input := Object new.
	result := (self command: { #identity. input }) remoteExecute.
	self assert: result identicalTo: input
]

{ #category : 'tests' }
PRCRemoteCommandTest >> testCloseDuringInstallationDoesNotRepopulateCache [
	| arrived release finished failure |

	arrived := Semaphore new.
	release := Semaphore new.
	finished := Semaphore new.
	server dispatcher register: 'Command.lookup' withSessionDo: [ :parameters :session |
		arrived signal.
		release wait.
		nil ].
	[
		[
			[ (self command: #(sum 1 2)) remoteExecute ]
				on: Exception do: [ :e | failure := e ]
		] ensure: [ finished signal ]
	] fork.
	[
		self deny: (arrived waitTimeoutMilliseconds: 5000).
		client close.
		release signal.
		self deny: (finished waitTimeoutMilliseconds: 5000).
		self assert: failure isNotNil.
		self assert: ((PRCConnection slotNamed: #installedCommands) read: client) isNil
	] ensure: [ release signal ]
]

{ #category : 'tests' }
PRCRemoteCommandTest >> testCloseDuringTargetConstructionDoesNotPublishClass [
	| owner |

	owner := server sessions anyOne.
	self should: [
		owner installCommandNamed: 'closing-probe' bytes: #[1] using: [
			| behavior |
			behavior := PRCCommandInstaller new
				installCommandPackage: self package named: fixtureClass name.
			owner close.
			behavior ]
	] raise: PRCConnectionClosed.
	self assert: ((PRCConnection slotNamed: #commandClasses) read: owner) isEmpty
]

{ #category : 'tests' }
PRCRemoteCommandTest >> testCloseReleasesInstalledClassProxies [

	(self command: #(sum 1 2)) remoteExecute.
	client close.
	self assert: ((PRCConnection slotNamed: #installedCommands) read: client) isNil
]

{ #category : 'tests' }
PRCRemoteCommandTest >> testClosedConnectionCannotExecute [

	client close.
	self should: [ (self command: #(sum 1 2)) remoteExecute ] raise: PRCConnectionClosed.
	self assert: installations equals: 0
]

{ #category : 'tests' }
PRCRemoteCommandTest >> testCommandHierarchyIsRejected [
	"Command hierarchies are intentionally outside the anonymous command contract."
	| package childDefinition childName |

	package := self package.
	childName := (fixtureClass name, 'Child') asSymbol.
	childDefinition := self package classes first.
	childDefinition
		className: childName;
		superclass: fixtureClass name;
		instanceVariables: '';
		methods: #();
		classSideMethods: #().
	package addClass: childDefinition.
	self should: [
		PRCCommandInstaller new
			installCommandPackage: package named: childName
	] raise: Error
]

{ #category : 'tests' }
PRCRemoteCommandTest >> testCommandMethodAndMetaclassLiteralsAreRebound [
	| installer behavior environment literal original |

	installer := PRCCommandInstaller new.
	behavior := installer
		installCommandPackage: self package named: fixtureClass name.
	environment := HEExtendedEnvironment new
		inner: Smalltalk globals;
		newClass: behavior;
		newSelector: #sumInputs;
		newMethod: (behavior methodDictionary at: #sumInputs);
		yourself.
	original := HEMethodLiteral for: (
		fixtureClass methodDictionary at: #sumInputs).
	literal := installer commandLiteral: original
		named: fixtureClass name for: behavior.
	self assert: (literal asLiteralIn: environment)
		identicalTo: environment newMethod.
	environment newSelector: #execute.
	self assert: (literal asLiteralIn: environment)
		identicalTo: (behavior methodDictionary at: #sumInputs).
	literal := installer
		commandLiteral: (HEExportedMetaclass for: fixtureClass class)
		named: fixtureClass name for: behavior.
	self assert: (literal asLiteralIn: environment)
		identicalTo: behavior class.
	environment
		newClass: behavior class;
		newSelector: #ownAnswer;
		newMethod: (behavior class methodDictionary at: #ownAnswer).
	literal := installer
		commandLiteral: (HEMethodLiteral for: (
			fixtureClass class methodDictionary at: #ownAnswer))
		named: fixtureClass name for: behavior.
	self assert: (literal asLiteralIn: environment)
		identicalTo: environment newMethod
]

{ #category : 'tests' }
PRCRemoteCommandTest >> testCommandsParticipateInAutoDebugSelection [

	client autoDebugFailures: true.
	self assert: (client shouldAutoDebugMethod: 'Command.execute' lane: 'interactive').
	self deny: (client shouldAutoDebugMethod: 'Command.execute' lane: 'bulk').
	client autoDebugFailures: false.
	self deny: (client shouldAutoDebugMethod: 'Command.execute' lane: 'interactive')
]

{ #category : 'tests' }
PRCRemoteCommandTest >> testCompiledMethodsAndHelpersExecute [
	| behavior |

	self assert: (self command: #(sum 17 25)) remoteExecute equals: 42.
	self assert: installations equals: 1.
	behavior := server sessions anyOne commandClassNamed: fixtureClass name.
	self assert: behavior superclass identicalTo: PRCRemoteCommand.
	self deny: (PRCRemoteCommand subclasses includes: behavior).
	self deny: (Smalltalk globals values identityIncludes: behavior)
]

{ #category : 'tests' }
PRCRemoteCommandTest >> testConcurrentFirstExecutionInstallsOnce [
	| finished answers failures lock |

	finished := Semaphore new.
	answers := OrderedCollection new.
	failures := OrderedCollection new.
	lock := Mutex new.
	5 timesRepeat: [
		[
			[
				[ | answer |
					answer := (self command: #(sum 20 22)) remoteExecute.
					lock critical: [ answers add: answer ]
				] on: Exception do: [ :e | lock critical: [ failures add: e messageText ] ]
			] ensure: [ finished signal ]
		] fork ].
	5 timesRepeat: [ self deny: (finished waitTimeoutMilliseconds: 10000) ].
	self assert: failures isEmpty description: failures printString.
	self assert: answers asArray equals: #(42 42 42 42 42).
	self assert: installations equals: 1
]

{ #category : 'tests' }
PRCRemoteCommandTest >> testDefaultExecutionKeepsLiveDebuggingAndReturnValue [

	self assertInteractiveDebuggingFor: #fail terminate: false
]

{ #category : 'tests' }
PRCRemoteCommandTest >> testDifferentConnectionsOwnDifferentDefinitions [
	| secondClient firstOwner secondOwner parameters definition method bytes stream writer secondClass |

	(self command: #(sum 20 22)) remoteExecute.
	firstOwner := server sessions anyOne.
	secondClient := PRCConnection connectTo: '127.0.0.1'
		port: server port dispatcher: PRCDispatcher new.
	secondClient autoDebugFailures: false.
	[
		secondOwner := server sessions detect: [ :each | each ~~ firstOwner ].
		definition := self package.
		method := HEMethod for: ((fixtureClass methodDictionary at: #ownAnswer) copy
			selector: #sumInputs;
			yourself).
		definition classes first methods: (
			(definition classes first methods reject: [
				:each | each name = #sumInputs ]) copyWith: method).
		stream := WriteStream on: ByteArray new.
		writer := HEBinaryReaderWriter new stream: stream.
		definition writeInto: writer.
		bytes := stream contents.
		parameters := self parameters.
		parameters at: 'bytes' put: bytes.
		secondClass := PRCCommandService install: parameters in: secondOwner.
		self assert: (secondClass new populateWith: #(sum 20 22); execute) equals: 73.
		self assert: (self command: #(sum 20 22)) remoteExecute equals: 42.
		self deny: secondClass == (firstOwner commandClassNamed: fixtureClass name).
		self assert: (Smalltalk globals at: fixtureClass name) identicalTo: fixtureClass
	] ensure: [ secondClient close ]
]

{ #category : 'tests' }
PRCRemoteCommandTest >> testEveryExecutionHasFreshInstanceState [

	self assert: (self command: #(increment)) remoteExecute equals: 1.
	self assert: (self command: #(increment)) remoteExecute equals: 1.
	self assert: installations equals: 1
]

{ #category : 'tests' }
PRCRemoteCommandTest >> testExecutableLiteralRejectedBeforeClassCreation [
	| package method |

	package := self package.
	method := package classes first methods first.
	method literals: (method literals copyWith: HESendMessage new).
	self should: [
		PRCCommandInstaller new installCommandPackage: package named: fixtureClass name
	] raise: Error.
	self assert: (Smalltalk globals at: fixtureClass name) identicalTo: fixtureClass
]

{ #category : 'tests' }
PRCRemoteCommandTest >> testExecutionCancellationDiscardsUnsentResults [
	| parameters entered gate completed owner before canceled call failure |

	parameters := self executionParametersFor: #(new 42).
	entered := Semaphore new.
	gate := Semaphore new.
	completed := Semaphore new.
	owner := server sessions anyOne.
	before := owner exportedCount.
	canceled := owner diagnostics at: 'canceled'.
	server dispatcher register: 'Command.execute' withSessionDo: [ :arguments :session |
		entered signal.
		gate wait.
		[ PRCCommandService execute: arguments in: session ]
			ensure: [ completed signal ] ].
	call := client request: 'Command.execute' with: parameters lane: 'bulk'.
	[
		self deny: (entered waitTimeoutMilliseconds: 5000).
		self assert: (client cancelRequest: call).
		failure := [ call wait ] on: PRCRemoteError do: [ :e | e ].
		self assert: failure code equals: 'Canceled'.
		self waitUntil: [ (owner diagnostics at: 'canceled') > canceled ].
		gate signal.
		self deny: (completed waitTimeoutMilliseconds: 5000).
		self waitUntil: [ (owner diagnostics at: 'activeBulk') = 0 ].
		self assert: owner exportedCount equals: before.
		self assert: client pendingCount equals: 0
	] ensure: [ gate signal ]
]

{ #category : 'tests' }
PRCRemoteCommandTest >> testExecutionFailureUsesRemoteError [

	self should: [ (self command: #(fail)) remoteExecute ] raise: PRCRemoteError.
	self assert: client isRunning
]

{ #category : 'tests' }
PRCRemoteCommandTest >> testExecutionTimeoutCancelsThePendingCall [
	| parameters entered gate completed owner canceled call |

	parameters := self executionParametersFor: #(sum 20 22).
	entered := Semaphore new.
	gate := Semaphore new.
	completed := Semaphore new.
	owner := server sessions anyOne.
	canceled := owner diagnostics at: 'canceled'.
	server dispatcher register: 'Command.execute' withSessionDo: [ :arguments :session |
		entered signal.
		gate wait.
		[ PRCCommandService execute: arguments in: session ]
			ensure: [ completed signal ] ].
	call := client request: 'Command.execute' with: parameters lane: 'bulk'.
	[
		self deny: (entered waitTimeoutMilliseconds: 5000).
		self should: [ call waitForMilliseconds: 20 ] raise: PRCCallTimeout.
		self assert: client pendingCount equals: 0.
		self waitUntil: [ (owner diagnostics at: 'canceled') > canceled ].
		gate signal.
		self deny: (completed waitTimeoutMilliseconds: 5000).
		self waitUntil: [ (owner diagnostics at: 'activeBulk') = 0 ]
	] ensure: [ gate signal ]
]

{ #category : 'tests' }
PRCRemoteCommandTest >> testExistingClassIsNotOverwritten [
	| original |

	original := Smalltalk globals at: fixtureClass name.
	self assert: (self command: #(sum 20 22)) remoteExecute equals: 42.
	self assert: (Smalltalk globals at: fixtureClass name) identicalTo: original.
	self deny: (server sessions anyOne commandClassNamed: fixtureClass name)
		== original.
	self assert: installations equals: 1
]

{ #category : 'tests' }
PRCRemoteCommandTest >> testExplicitInteractiveExecutionKeepsDebugTermination [

	self assertInteractiveDebuggingFor: #interactiveFail terminate: true
]

{ #category : 'tests' }
PRCRemoteCommandTest >> testFailedInstallationRemovesNewClasses [

	self should: [
		PRCFailingCommandInstaller new
			installCommandPackage: self package
			named: fixtureClass name
	] raise: Error.
	self assert: (Smalltalk globals at: fixtureClass name) identicalTo: fixtureClass
]

{ #category : 'tests' }
PRCRemoteCommandTest >> testIncompatibleBaseLayoutRejectedBeforeClassCreation [
	| parameters |

	parameters := self parameters.
	parameters at: 'baseSlots' put: #('different').
	self should: [ PRCCommandService install: parameters in: server sessions anyOne ] raise: Error.
	self assert: (Smalltalk globals at: fixtureClass name) identicalTo: fixtureClass
]

{ #category : 'tests' }
PRCRemoteCommandTest >> testIncompatibleRuntimeRejectedBeforeClassCreation [
	| parameters |

	parameters := self parameters.
	parameters at: 'wordSize' put: Smalltalk wordSize + 1.
	self should: [ PRCCommandService install: parameters in: server sessions anyOne ] raise: Error.
	self assert: (Smalltalk globals at: fixtureClass name) identicalTo: fixtureClass
]

{ #category : 'tests' }
PRCRemoteCommandTest >> testInstallationDoesNotWriteHistoryOrAnnounceChanges [
	| changesSize entries announcements globals subclasses packages |

	changesSize := FileLocator changes size.
	entries := EpMonitor current log entriesCount.
	announcements := OrderedCollection new.
	globals := Smalltalk globals size.
	subclasses := PRCRemoteCommand subclasses.
	packages := Smalltalk globals organization packages size.
	SystemAnnouncer uniqueInstance
		when: SystemAnnouncement
		do: [ :each | announcements add: each ]
		for: self.
	[
		self assert: (self command: #(sum 20 22)) remoteExecute equals: 42.
		self assert: FileLocator changes size equals: changesSize.
		self assert: EpMonitor current log entriesCount equals: entries.
		self assert: announcements isEmpty description: announcements printString.
		self assert: Smalltalk globals size equals: globals.
		self assert: PRCRemoteCommand subclasses equals: subclasses.
		self assert: Smalltalk globals organization packages size equals: packages
	] ensure: [ SystemAnnouncer uniqueInstance unsubscribe: self ]
]

{ #category : 'tests' }
PRCRemoteCommandTest >> testInstallationFailureRestoresAnnouncements [
	| package events |

	package := self package.
	package classes first superclass: #Object.
	self should: [
		PRCCommandInstaller new
			installCommandPackage: package named: fixtureClass name
	] raise: Error.
	events := OrderedCollection new.
	SystemAnnouncer uniqueInstance when: Announcement
		do: [ :each | events add: each ] for: self.
	[
		SystemAnnouncer uniqueInstance announce:
			Announcement new.
		self assert: events size equals: 1
	] ensure: [ SystemAnnouncer uniqueInstance unsubscribe: self ]
]

{ #category : 'tests' }
PRCRemoteCommandTest >> testInstalledExecutionUsesOneRequest [
	| command before |

	command := self command: #(sum 20 22).
	command ensureInstalled.
	before := (PRCConnection slotNamed: #nextId) read: client.
	self assert: command remoteExecute equals: 42.
	self assert: ((PRCConnection slotNamed: #nextId) read: client) - before equals: 1
]

{ #category : 'tests' }
PRCRemoteCommandTest >> testInstallsOnlyOnceAcrossInstances [

	3 timesRepeat: [
		self assert: (self command: #(sum 20 22)) remoteExecute equals: 42 ].
	self assert: installations equals: 1
]

{ #category : 'tests' }
PRCRemoteCommandTest >> testInvalidArgumentsAreRejectedBeforeSending [
	| target before |

	target := client ensureCommandInstalled: fixtureClass.
	before := (PRCConnection slotNamed: #nextId) read: client.
	self should: [
		client executeCommand: target arguments: Object new lane: nil
	] raise: PRCInvalidParametersError.
	self assert: ((PRCConnection slotNamed: #nextId) read: client) equals: before
]

{ #category : 'tests' }
PRCRemoteCommandTest >> testMissingEncoderRejectedBeforeClassCreation [
	| package method |

	package := self package.
	method := package classes first methods first.
	(method class slotNamed: #encoderClassName) write: 'PRCMissingCommandEncoder' to: method.
	self should: [
		PRCCommandInstaller new installCommandPackage: package named: fixtureClass name
	] raise: Error.
	self assert: (Smalltalk globals at: fixtureClass name) identicalTo: fixtureClass
]

{ #category : 'tests' }
PRCRemoteCommandTest >> testMissingGlobalRejectedBeforeClassCreation [
	| package definition method |

	package := self package.
	definition := package classes first.
	method := definition methods first.
	method literals: (method literals copyWith: (HEGlobalVariable for: (GlobalVariable key: #PRCMissingCommandDependency value: nil))).
	self should: [
		PRCCommandInstaller new installCommandPackage: package named: fixtureClass name
	] raise: Error.
	self assert: (Smalltalk globals at: fixtureClass name) identicalTo: fixtureClass
]

{ #category : 'tests' }
PRCRemoteCommandTest >> testNilAnswerIsCopied [

	self assert: (self command: { #nil }) remoteExecute isNil
]

{ #category : 'tests' }
PRCRemoteCommandTest >> testNonCommandClassIsRejected [

	self should: [
		client executeCommand: (client environment at: #Object)
			arguments: #() lane: nil
	] raise: PRCRemoteError
]

{ #category : 'tests' }
PRCRemoteCommandTest >> testObjectResultIsTargetProxy [
	| result |

	result := (self command: #(new 42)) remoteExecute.
	self assert: (PRCRemoteObject isProxy: result).
	self assert: result first equals: 42.
	self assert: result prcConnection identicalTo: client
]

{ #category : 'tests' }
PRCRemoteCommandTest >> testOldPopulationEndpointIsGone [

	self should: [
		server dispatcher dispatch: 'Command.populate' with: nil in: nil
	] raise: PRCUnknownMethodError
]

{ #category : 'tests' }
PRCRemoteCommandTest >> testReconnectInstallsFreshAnonymousClass [
	| previous owner current |

	(self command: #(sum 1 2)) remoteExecute.
	owner := server sessions anyOne.
	previous := owner commandClassNamed: fixtureClass name.
	client close.
	self waitUntil: [
		((PRCConnection slotNamed: #commandClasses) read: owner) isEmpty ].
	client := PRCConnection connectTo: '127.0.0.1'
		port: server port dispatcher: PRCDispatcher new.
	client autoDebugFailures: false.
	self assert: (self command: #(sum 19 23)) remoteExecute equals: 42.
	current := (server sessions detect: #isRunning)
		commandClassNamed: fixtureClass name.
	self deny: current == previous.
	self assert: current superclass identicalTo: PRCRemoteCommand
]

{ #category : 'tests' }
PRCRemoteCommandTest >> testReturnedCommandIsStillAProxy [
	| result |

	result := (self command: #(self)) remoteExecute.
	self assert: (PRCRemoteObject isProxy: result).
	self assert: result prcConnection identicalTo: client.
	self assert: result execute prcReference identifier
		equals: result prcReference identifier
]

{ #category : 'tests' }
PRCRemoteCommandTest >> testScalarExecutionDoesNotExportTemporaryCommand [
	| command peer before |

	command := self command: #(sum 20 22).
	command ensureInstalled.
	peer := server sessions anyOne.
	before := peer exportedCount.
	self assert: command remoteExecute equals: 42.
	self assert: peer exportedCount equals: before
]

{ #category : 'tests' }
PRCRemoteCommandTest >> testSelfClassLiteralsResolveToAnonymousClass [
	| behavior |

	behavior := PRCCommandInstaller new
		installCommandPackage: self package named: fixtureClass name.
	self assert: behavior new ownClass identicalTo: behavior.
	self assert: behavior new ownClassFromBlock identicalTo: behavior.
	self assert: behavior ownAnswer equals: 73.
	self assert: (Smalltalk globals at: fixtureClass name) identicalTo: fixtureClass
]

{ #category : 'tests' }
PRCRemoteCommandTest >> testSessionRejectsAnotherConnectionsCommandClass [
	| secondClient owner parameters |

	(self command: #(sum 20 22)) remoteExecute.
	owner := server sessions anyOne.
	parameters := Dictionary newFrom: {
		'receiver' -> (owner commandClassNamed: fixtureClass name).
		'arguments' -> #(sum 20 22) }.
	secondClient := PRCConnection connectTo: '127.0.0.1'
		port: server port dispatcher: PRCDispatcher new.
	[
		self should: [
			PRCCommandService execute: parameters
				in: (server sessions detect: [ :each | each ~~ owner ])
		] raise: PRCInvalidTargetError
	] ensure: [ secondClient close ]
]

{ #category : 'tests' }
PRCRemoteCommandTest >> testTargetInputKeepsIdentity [
	| input result |

	input := (client environment at: #OrderedCollection) new.
	result := (self command: { #identity. input }) remoteExecute.
	self assert: result prcReference identifier equals: input prcReference identifier
]

{ #category : 'helpers' }
PRCRemoteCommandTest >> waitUntil: aBlock [
	| deadline |

	deadline := Time millisecondClockValue + 5000.
	[ aBlock value ] whileFalse: [
		Time millisecondClockValue >= deadline ifTrue: [
			self fail: 'Timed out waiting for RPC state' ].
		(Delay forMilliseconds: 5) wait ]
]
