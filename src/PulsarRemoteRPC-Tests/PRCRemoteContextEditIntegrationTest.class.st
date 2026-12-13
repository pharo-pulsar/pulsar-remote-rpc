Class {
	#name : 'PRCRemoteContextEditIntegrationTest',
	#superclass : 'TestCase',
	#instVars : [
		'server',
		'client',
		'remoteSession',
		'sessionReady',
		'callDone',
		'caller',
		'callResult',
		'callError',
		'debuggerModel',
		'contextModel',
		'editor',
		'buffer',
		'notices',
		'originalMethods',
		'selectedFrame'
	],
	#category : 'PulsarRemoteRPC-Tests',
	#package : 'PulsarRemoteRPC-Tests'
}

{ #category : 'private' }
PRCRemoteContextEditIntegrationTest >> accept: aString [

	buffer text: aString.
	^ editor saveContent
]

{ #category : 'private' }
PRCRemoteContextEditIntegrationTest >> assertProceedsWith: aValue [

	remoteSession proceed.
	self deny: (callDone waitTimeoutMilliseconds: 3000).
	self assert: callError isNil.
	self assert: callResult equals: aValue.
	self assert: server sessions first debugSessions isEmpty
]

{ #category : 'running' }
PRCRemoteContextEditIntegrationTest >> setUp [

	super setUp.
	originalMethods := {
		{ PRCContextEditFixture. #editValue }.
		{ PRCContextEditFixture. #editBlockValue }.
		{ PRCContextEditFixture class. #editClassValue }
	} collect: [ :entry |
		{ entry first. entry second.
			(entry first methodDictionary at: entry second) sourceCode.
			(entry first protocolOfSelector: entry second) name } ].
	sessionReady := Semaphore new.
	callDone := Semaphore new.
	server := PRCServer new.
	server dispatcher
		register: 'ContextEdit.instance' do: [ :ignored | PRCContextEditFixture new editValue ];
		register: 'ContextEdit.block' do: [ :ignored | PRCContextEditFixture new editBlockValue ];
		register: 'ContextEdit.class' do: [ :ignored | PRCContextEditFixture editClassValue ].
	server startOnPort: 0.
	client := PRCConnection connectTo: '127.0.0.1' port: server port dispatcher: PRCDispatcher new.
	client autoDebugFailures: false.
	client prefetchEnabled: false.
	client onDebugStarted: [ :session | remoteSession := session. sessionReady signal ]
]

{ #category : 'private' }
PRCRemoteContextEditIntegrationTest >> start: operationName selector: selectorString block: blockBoolean side: sideString [

	caller := [
		[ callResult := client call: operationName with: nil timeoutMilliseconds: 20 debug: true ]
			on: Error do: [ :e | callError := e ].
		callDone signal
	] forkAt: Processor userBackgroundPriority.
	self deny: (sessionReady waitTimeoutMilliseconds: 3000).
	selectedFrame := remoteSession frames detect: [ :each |
		each selector = selectorString and: [
			each side = sideString and: [ each isBlockContext = blockBoolean ] ] ].
	debuggerModel := PRCRemoteDebuggerModel newEnvironment: PvEnvironmentModel onSystem entity: remoteSession.
	notices := PRCContextEditNotifications new.
	contextModel := PRCContextEditModelFixture
		newEnvironment: PvEnvironmentModel onSystem
		debuggerModel: debuggerModel
		context: selectedFrame.
	contextModel compilationNotifier: notices.
	buffer := PRCContextEditBuffer new.
	buffer text: contextModel sourceCode.
	buffer interactionModel: Object new.
	editor := PRCContextEditEditorFixture basicNew.
	editor configureModel: contextModel buffer: buffer center: notices
]

{ #category : 'running' }
PRCRemoteContextEditIntegrationTest >> tearDown [

	[
		remoteSession ifNotNil: [ remoteSession terminate ].
		client ifNotNil: [ client close ].
		server ifNotNil: [ server stop ].
		caller ifNotNil: [ caller isTerminated ifFalse: [ caller terminate ] ]
	] ensure: [
		originalMethods ifNotNil: [
			originalMethods do: [ :entry |
				entry first compile: entry third classified: entry fourth ] ].
		super tearDown ]
]

{ #category : 'tests' }
PRCRemoteContextEditIntegrationTest >> testAcceptBlockRestartsItsHomeMethod [

	self start: 'ContextEdit.block' selector: 'editBlockValue' block: true side: 'instance'.
	self assert: selectedFrame activeHome notNil.
	self assert: (self accept: 'editBlockValue
	^ 44').
	self deny: contextModel entity isBlockContext.
	self assert: contextModel entity selector equals: 'editBlockValue'.
	self assertProceedsWith: 44
]

{ #category : 'tests' }
PRCRemoteContextEditIntegrationTest >> testAcceptCompilesClassSideOnPeer [
	| source protocol |

	self start: 'ContextEdit.class' selector: 'editClassValue' block: false side: 'class'.
	source := 'editClassValue
	^ 43'.
	protocol := (PRCContextEditFixture class protocolOfSelector: #editClassValue) name.
	self assert: (self accept: source).
	self assert: (PRCContextEditFixture class methodDictionary at: #editClassValue) sourceCode equals: source.
	self assert: (PRCContextEditFixture class protocolOfSelector: #editClassValue) name equals: protocol.
	self assert: contextModel entity side equals: 'class'.
	self assertProceedsWith: 43
]

{ #category : 'tests' }
PRCRemoteContextEditIntegrationTest >> testAcceptCompilesPeerMethodAndRestartsActivation [
	| source protocol |

	self start: 'ContextEdit.instance' selector: 'editValue' block: false side: 'instance'.
	source := 'editValue
	^ 42'.
	protocol := (PRCContextEditFixture protocolOfSelector: #editValue) name.
	self assert: (self accept: source).
	self assert: (PRCContextEditFixture methodDictionary at: #editValue) sourceCode equals: source.
	self assert: (PRCContextEditFixture protocolOfSelector: #editValue) name equals: protocol.
	self assert: contextModel sourceCode equals: source.
	self assert: contextModel entity selector equals: 'editValue'.
	self deny: contextModel entity identicalTo: selectedFrame.
	self assert: (callDone waitTimeoutMilliseconds: 40).
	self assert: remoteSession isLive.
	self assertProceedsWith: 42
]

{ #category : 'tests' }
PRCRemoteContextEditIntegrationTest >> testConcurrentPeerEditIsNotOverwritten [
	| newer edited |

	self start: 'ContextEdit.instance' selector: 'editValue' block: false side: 'instance'.
	newer := 'editValue
	^ 99'.
	edited := 'editValue
	^ 42'.
	PRCContextEditFixture compile: newer classified: 'editing fixtures'.
	self deny: (self accept: edited).
	self assert: (PRCContextEditFixture methodDictionary at: #editValue) sourceCode equals: newer.
	self assert: buffer text equals: edited.
	self assert: editor isDirty.
	self assert: remoteSession isLive.
	self assert: (notices messages last includesSubstring: 'Reload or merge').
	self assert: (callDone waitTimeoutMilliseconds: 30)
]

{ #category : 'tests' }
PRCRemoteContextEditIntegrationTest >> testGtkRealPresenterAcceptAndRefresh [
	| presenter actualModel source |

	presenter := nil.
	source := 'editValue
	^ 46'.
	self start: 'ContextEdit.instance' selector: 'editValue' block: false side: 'instance'.
	actualModel := PRCRemoteContextModel
		newEnvironment: PvEnvironmentModel onSystem
		debuggerModel: debuggerModel
		context: selectedFrame.
	self withGtk: [
		| code saved |
		[
			presenter := PRCRemoteContextEditor newApplication: PulsarApplication running.
			presenter notificationCenter: notices.
			presenter model: actualModel.
			code := presenter editorPresenter.
			code text: source.
			presenter markDirty.
			saved := presenter saveContent.
			self assert: saved description: 'The real context presenter refused Accept'.
			"An undocked presenter has no debugger owner to forward this notification."
			presenter eventContextChanged: (PulsarDebuggerContextChanged new
				value: actualModel;
				updateTopContext: true;
				yourself).
			self assert: actualModel sourceCode equals: source.
			self assert: code text withInternalLineEndings equals: source withInternalLineEndings.
			self deny: presenter isDirty.
			self assert: actualModel entity selector equals: 'editValue'
		] ensure: [
			presenter ifNotNil: [ presenter announcer unsubscribe: presenter ] ] ].
	self assert: (PRCContextEditFixture methodDictionary at: #editValue) sourceCode equals: source.
	self assert: (callDone waitTimeoutMilliseconds: 30).
	self assertProceedsWith: 46
]

{ #category : 'tests' }
PRCRemoteContextEditIntegrationTest >> testSelectorChangeIsRejectedWithoutRestart [
	| original |

	self start: 'ContextEdit.instance' selector: 'editValue' block: false side: 'instance'.
	original := contextModel sourceCode.
	self deny: (self accept: 'differentSelector ^ 42').
	self assert: (PRCContextEditFixture methodDictionary at: #editValue) sourceCode equals: original.
	self deny: (PRCContextEditFixture selectors includes: #differentSelector).
	self assert: contextModel entity identicalTo: selectedFrame.
	self assert: editor isDirty.
	self assert: remoteSession isLive
]

{ #category : 'tests' }
PRCRemoteContextEditIntegrationTest >> testSyntaxErrorKeepsPeerMethodAndBufferUnchanged [
	| original source |

	self start: 'ContextEdit.instance' selector: 'editValue' block: false side: 'instance'.
	original := (PRCContextEditFixture methodDictionary at: #editValue) sourceCode.
	source := 'editValue ^ ('.
	self deny: (self accept: source).
	self assert: (PRCContextEditFixture methodDictionary at: #editValue) sourceCode equals: original.
	self assert: buffer text equals: source.
	self assert: editor isDirty.
	self assert: remoteSession isLive.
	self assert: notices messages notEmpty.
	self assert: (callDone waitTimeoutMilliseconds: 30)
]

{ #category : 'private' }
PRCRemoteContextEditIntegrationTest >> withGtk: aBlock [

	^ PRCGilWaitTest new withGtk: aBlock
]
