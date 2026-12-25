"
I exercise normal compiled-method proxy decoding and local AST caching over real loopback RPC. I also verify that frame-specific debugger facades preserve their snapshots without attaching a debugger context to canonical browsing proxies. My fixtures and handlers belong to each test, and every connection and server is released in tearDown.
"
Class {
	#name : 'PRCRemoteMethodProxyTest',
	#superclass : 'TestCase',
	#instVars : [
		'server',
		'client'
	],
	#category : 'PulsarRemoteRPC-Tests',
	#package : 'PulsarRemoteRPC-Tests'
}

{ #category : 'fixtures' }
PRCRemoteMethodProxyTest class >> classSideRemoteMethodFixture [

	^ #classSide
]

{ #category : 'fixtures' }
PRCRemoteMethodProxyTest >> debugMethodFixture [

	self error: 'Remote method proxy fixture'
]

{ #category : 'helpers' }
PRCRemoteMethodProxyTest >> proxyClassForClassNamed: classNameString kind: kindString [
	| metadata descriptor |

	metadata := Dictionary newFrom: { 'className' -> classNameString }.
	kindString ifNotNil: [ metadata at: 'kind' put: kindString ].
	descriptor := PRCReference
		session: 'classifier-test'
		owner: 'peer'
		id: 1
		metadata: metadata.
	^ client proxyClassFor: descriptor
]

{ #category : 'helpers' }
PRCRemoteMethodProxyTest >> recordMethodInvocations [
	| selectors |

	selectors := OrderedCollection new.
	server dispatcher
		register: 'Object.invoke'
		withSessionDo: [ :parameters :session |
			selectors add: (parameters at: 'selector').
			PRCObjectService invoke: parameters in: session ].
	^ selectors
]

{ #category : 'helpers' }
PRCRemoteMethodProxyTest >> remoteMethod [
	| method |

	method := (client environment at: self class name) >> #remoteMethodFixture.
	self assert: (PRCRemoteObject localClassOf: method)
		equals: PRCRemoteMethod.
	^ method
]

{ #category : 'fixtures' }
PRCRemoteMethodProxyTest >> remoteMethodFixture [

	^ 1
]

{ #category : 'running' }
PRCRemoteMethodProxyTest >> setUp [

	super setUp.
	server := PRCServer new startOnPort: 0.
	client := PRCConnection
		connectTo: '127.0.0.1'
		port: server port
		dispatcher: PRCDispatcher new.
	client autoDebugFailures: false
]

{ #category : 'running' }
PRCRemoteMethodProxyTest >> tearDown [

	[ client ifNotNil: [ client close ] ] ensure: [
		[ server ifNotNil: [ server stop ] ] ensure: [ super tearDown ] ]
]

{ #category : 'tests' }
PRCRemoteMethodProxyTest >> testAstIsLocalAndReusedWithoutPeerAstHelpers [
	| method ast selectors |

	method := self remoteMethod.
	selectors := self recordMethodInvocations.
	ast := method ast.
	self deny: (PRCRemoteObject isProxy: ast).
	self assert: ast selector equals: #remoteMethodFixture.
	self assert: method ast identicalTo: ast.
	self deny: (selectors includes: 'ast').
	self deny: (selectors includes: 'hasBreakpoint').
	self deny: (BreakpointIconStyler new shouldStyleNode: ast)
]

{ #category : 'tests' }
PRCRemoteMethodProxyTest >> testCachedAstSurvivesDisconnect [
	| method ast source |

	method := self remoteMethod.
	ast := method ast.
	source := method sourceCode.
	client close.
	self assert: method ast identicalTo: ast.
	self assert: method sourceCode equals: source
]

{ #category : 'tests' }
PRCRemoteMethodProxyTest >> testCanonicalMethodIdentity [
	| method |

	method := self remoteMethod.
	self assert: ((client environment at: self class name) >> #remoteMethodFixture)
		identicalTo: method.
	self assert: (client objectFor: method prcReference) identicalTo: method
]

{ #category : 'tests' }
PRCRemoteMethodProxyTest >> testClassSideMethodKeepsItsOwner [
	| behavior method |

	behavior := (client environment at: self class name) classSide.
	method := behavior >> #classSideRemoteMethodFixture.
	self assert: (PRCRemoteObject localClassOf: method)
		equals: PRCRemoteMethod.
	self assert: method context isNil.
	self assert: method methodClass identicalTo: behavior.
	self assert: method selector equals: #classSideRemoteMethodFixture.
	self assert: method ast selector equals: #classSideRemoteMethodFixture
]

{ #category : 'tests' }
PRCRemoteMethodProxyTest >> testDebuggerFacadeDoesNotCaptureCanonicalProxyContext [

	self withDebugFrameDo: [ :frame :session |
		| canonical facade ast |
		canonical := frame methodClass >> frame selector asSymbol.
		self assert: (PRCRemoteObject localClassOf: canonical)
			equals: PRCRemoteMethod.
		facade := frame method.
		self assert: facade context identicalTo: frame.
		self deny: facade identicalTo: canonical.
		self assert: canonical context isNil.
		self assert: facade methodClass identicalTo: canonical methodClass.
		self assert: facade selector equals: canonical selector.
		self assert: facade protocolName equals: frame protocol.
		self assert: facade initialPC equals: 1.
		ast := facade ast.
		self deny: (PRCRemoteObject isProxy: ast).
		session terminate.
		self assert: facade ast identicalTo: ast.
		self assert: facade sourceCode equals: ast sourceCode ]
]

{ #category : 'tests' }
PRCRemoteMethodProxyTest >> testDebuggerSnapshotSourceChangeInvalidatesAst [

	self withDebugFrameDo: [ :frame :session |
		| facade ast source |
		facade := frame method.
		ast := facade ast.
		source := 'debugMethodFixture', String cr, String cr, String tab, '^ 2'.
		frame frameValues at: 'source' put: source.
		self deny: facade ast identicalTo: ast.
		self assert: facade ast sourceCode equals: source ]
]

{ #category : 'tests' }
PRCRemoteMethodProxyTest >> testMethodKindsDoNotCaptureClassesOrCompiledBlocks [

	self assert: (self proxyClassForClassNamed: 'CompiledMethod' kind: 'class')
		equals: PRCRemoteClass.
	self assert: (self proxyClassForClassNamed: 'CompiledBlock' kind: nil)
		equals: PRCRemoteObject.
	self assert: (self proxyClassForClassNamed: 'FFICompiledMethod' kind: nil)
		equals: PRCRemoteMethod.
	self assert: (self proxyClassForClassNamed: 'PeerOnlyCompiledMethodSubclass' kind: 'method')
		equals: PRCRemoteMethod
]

{ #category : 'tests' }
PRCRemoteMethodProxyTest >> testMethodSubclassExportsAreExplicitlyTagged [
	| metadata |

	metadata := PRCReference metadataFor: (FFICompiledMethod basicNew: 0 header: 0).
	self assert: (metadata at: 'kind' ifAbsent: [ nil ]) equals: 'method'.
	self deny: ((PRCReference metadataFor: (CompiledBlock basicNew: 0 header: 0))
		at: 'kind' ifAbsent: [ nil ]) equals: 'method'
]

{ #category : 'tests' }
PRCRemoteMethodProxyTest >> testOrdinaryMethodDoesNotNeedDebuggerContext [
	| method localMethod |

	method := self remoteMethod.
	localMethod := self class methodDictionary at: #remoteMethodFixture.
	self assert: method context isNil.
	self assert: method selector equals: #remoteMethodFixture.
	self assert: method methodClass name equals: self class name.
	self assert: method sourceCode equals: localMethod sourceCode.
	self assert: method protocolName equals: localMethod protocolName.
	self assert: method initialPC equals: localMethod initialPC
]

{ #category : 'tests' }
PRCRemoteMethodProxyTest >> testReplacementDoesNotRetargetAnOldMethodProxy [
	| original protocol oldMethod oldAst replacement |

	original := (self class methodDictionary at: #remoteMethodFixture) sourceCode.
	protocol := (self class methodDictionary at: #remoteMethodFixture) protocolName.
	oldMethod := self remoteMethod.
	oldAst := oldMethod ast.
	[
		self class
			compile: 'remoteMethodFixture', String cr, String cr, String tab, '^ 2'
			classified: protocol.
		replacement := (client environment at: self class name) >> #remoteMethodFixture.
		self deny: replacement identicalTo: oldMethod.
		self deny: replacement ast sourceCode equals: oldAst sourceCode.
		self assert: oldMethod ast identicalTo: oldAst.
		self assert: oldMethod sourceCode equals: original
	] ensure: [ self class compile: original classified: protocol ]
]

{ #category : 'tests' }
PRCRemoteMethodProxyTest >> testSourceChangeInvalidatesCachedAst [
	| method source firstAst localMethod |

	method := self remoteMethod.
	localMethod := self class methodDictionary at: #remoteMethodFixture.
	source := localMethod sourceCode.
	server dispatcher
		register: 'Object.invoke'
		withSessionDo: [ :parameters :session |
			((parameters at: 'receiver') == localMethod
				and: [ (parameters at: 'selector') = 'sourceCode' ])
				ifTrue: [ session export: source ]
				ifFalse: [ PRCObjectService invoke: parameters in: session ] ].
	firstAst := method ast.
	source := 'remoteMethodFixture', String cr, String cr, String tab, '^ 2'.
	self deny: method ast identicalTo: firstAst.
	self assert: method ast sourceCode equals: source.
	self assert: method ast selector equals: #remoteMethodFixture
]

{ #category : 'helpers' }
PRCRemoteMethodProxyTest >> withDebugFrameDo: aBlock [
	| session started proxy |

	started := Semaphore new.
	[
		client onDebugStarted: [ :remoteSession |
			session := remoteSession.
			started signal ].
		proxy := (client environment at: self class name) new.
		client
			request: 'Object.invoke'
			with: (Dictionary newFrom: {
				'receiver' -> proxy prcReference.
				'selector' -> 'debugMethodFixture'.
				'arguments' -> #() })
			lane: 'interactive'
			hold: nil
			debug: true.
		self deny: (started waitTimeoutMilliseconds: 3000).
		^ aBlock
			value: (session frames detect: [ :each |
				each selector = 'debugMethodFixture' ])
			value: session
	] ensure: [ session ifNotNil: [ session terminate ] ]
]
