Class {
	#name : 'PRCInspectionTest',
	#superclass : 'TestCase',
	#instVars : [
		'server',
		'client'
	],
	#category : 'PulsarRemoteRPC-Tests',
	#package : 'PulsarRemoteRPC-Tests'
}

{ #category : 'helpers' }
PRCInspectionTest >> disconnectedInspectionProxyForClassNamed: classNameString kind: kindString [
	| metadata descriptor |

	metadata := Dictionary newFrom: {
		'className' -> classNameString.
		'kind' -> kindString }.
	descriptor := PRCReference
		session: 'inspection-test'
		owner: 'peer'
		id: 1
		metadata: metadata.
	^ PRCRemoteObject on: nil reference: descriptor
]

{ #category : 'helpers' }
PRCInspectionTest >> expectedTitlesFrom: anInspectedObject [
	"Titles the stock inspector shows for that local object, including panel activation."
	^ ( ( StInspectionCollector on: anInspectedObject ) collectInspectionContexts collect: [ :each | each title ] ) asSortedCollection asArray
]

{ #category : 'helpers' }
PRCInspectionTest >> inspectionPresenterFor: objectProxy titled: titleString [
	| context builder |

	context := objectProxy inspectionContexts
		detect: [ :each | each title = titleString ].
	self deny: (context isKindOf: StErrorContext).
	builder := SpPresenterBuilder new
		application: PulsarApplication running;
		yourself.
	^ context basicNewInspectionPresenter: builder
]

{ #category : 'helpers' }
PRCInspectionTest >> inspectionProxy: remoteProxy withClassName: classNameString [
	| original metadata descriptor |

	original := remoteProxy prcReference.
	metadata := original metadata.
	metadata at: 'className' put: classNameString.
	descriptor := PRCReference
		session: original sessionId
		owner: original ownerId
		id: original identifier
		metadata: metadata.
	descriptor generation: original generation.
	^ PRCRemoteObject on: client reference: descriptor
]

{ #category : 'helpers' }
PRCInspectionTest >> recordInspectionInvocations [
	"Reject IDE-only renderers and the optional compiled-code IR extension."
	| selectors |

	selectors := OrderedCollection new.
	server dispatcher
		register: 'Object.invoke'
		withSessionDo: [ :parameters :session |
			| selector receiver |
			selector := parameters at: 'selector'.
			receiver := parameters at: 'receiver'.
			selectors add: selector.
			(#('inspectorIconName' 'hasPragmas' 'inspectionAST:' 'inpectionIr:' 'inspectionSource:') includes: selector) ifTrue: [
				Error signal: 'Inspector helpers must be resolved locally' ].
			(selector = 'ir' and: [ receiver isKindOf: CompiledCode ]) ifTrue: [
				Error signal: 'Compiled-code IR must be read through sourceNode' ].
			PRCObjectService invoke: parameters in: session ].
	^ selectors
]

{ #category : 'tests' }
PRCInspectionTest >> setUp [
	super setUp.
	server := PRCServer new.
	server startOnPort: 0.
	client := PRCConnection connectTo: '127.0.0.1' port: server port dispatcher: PRCDispatcher new.
	client autoDebugFailures: false.
	client prefetchEnabled: false
]

{ #category : 'tests' }
PRCInspectionTest >> tearDown [
	[ client ifNotNil: [ client close ] ] on: Error do: [ :error | nil ].
	[ server ifNotNil: [ server stop ] ] on: Error do: [ :error | nil ].
	super tearDown
]

{ #category : 'tests' }
PRCInspectionTest >> testASTNodePresenterStaysLocal [
	| node selectors presenter exports |

	node := ((client environment at: #OrderedCollection) compiledMethodAt: #add:) sourceNode.
	selectors := self recordInspectionInvocations.
	exports := client exportedCount.
	presenter := self inspectionPresenterFor: node titled: 'AST'.
	self assert: presenter class identicalTo: PulsarApplication running backend treeClass.
	self assert: presenter roots first identicalTo: node.
	self deny: node children isEmpty.
	self deny: (presenter display value: node) isEmpty.
	self assert: client exportedCount equals: exports.
	self deny: (selectors includes: 'inspectionAST:')
]

{ #category : 'tests' }
PRCInspectionTest >> testClassInspectorIconUsesLocalMetaclassWithoutConnection [
	| proxy |

	proxy := self
		disconnectedInspectionProxyForClassNamed: 'OrderedCollection'
		kind: 'class'.
	self assert: proxy inspectorIconName equals: OrderedCollection class systemIconName
]

{ #category : 'tests' }
PRCInspectionTest >> testClassPanelsComeFromTheProxy [
	| proxy |
	proxy := client environment at: #OrderedCollection.
	self assert: ( proxy prcInspectionMethodFor: #inspectionClassDefinition: ) methodClass == PRCRemoteClass.
	self assert: ( proxy prcInspectionMethodFor: #inspectionAllReferences: ) methodClass == PRCRemoteClass.
	self assert: ( proxy prcInspectionMethodFor: #inspectionClassComment: ) methodClass == Class
]

{ #category : 'tests' }
PRCInspectionTest >> testClassProxyUsesTheLocalClassPanels [
	| proxy titles |
	proxy := client environment at: #OrderedCollection.
	titles := ( proxy inspectionContexts collect: [ :each | each title ] ) asSortedCollection asArray.
	self assert: titles equals: ( self expectedTitlesFrom: OrderedCollection ).
	self assert: ( titles includes: 'Definition' ).
	self assert: ( titles includes: 'All References' ).
	self deny: ( titles includes: 'Items' )
]

{ #category : 'tests' }
PRCInspectionTest >> testCollectorIsTheInspectionExtensionPoint [
	| proxy collector |
	proxy := client environment at: #OrderedCollection.
	collector := proxy prcInspectionCollector.
	self assert: collector class == PRCInspectionCollector.
	self assert: collector inspectedObject == proxy.
	self assert: collector inspectionClass == OrderedCollection class
]

{ #category : 'tests' }
PRCInspectionTest >> testIRNodePresenterStaysLocal [
	| ir selectors presenter exports |

	ir := ((client environment at: #OrderedCollection) compiledMethodAt: #add:) sourceNode ir.
	selectors := self recordInspectionInvocations.
	exports := client exportedCount.
	presenter := self inspectionPresenterFor: ir titled: 'Symbolic'.
	self assert: presenter class identicalTo: SpCodePresenter.
	self assert: presenter text asString equals: ir longPrintString trimBoth.
	self assert: client exportedCount equals: exports.
	self deny: (selectors includes: 'inpectionIr:')
]

{ #category : 'tests' }
PRCInspectionTest >> testInactiveMethodPanelsAreHidden [
	| methodProxy titles |
	methodProxy := ( client environment at: #OrderedCollection ) compiledMethodAt: #add:.
	titles := methodProxy inspectionContexts collect: [ :each | each title ].
	self deny: ( titles includes: 'Items' ).
	self deny: ( titles includes: 'Pragmas' )
]

{ #category : 'tests' }
PRCInspectionTest >> testInspectorIconDoesNotInvokePeer [
	| proxy selectors |

	proxy := (client environment at: #OrderedCollection) new.
	selectors := self recordInspectionInvocations.
	self assert: proxy inspectorIconName equals: OrderedCollection systemIconName.
	self assert: selectors isEmpty
]

{ #category : 'tests' }
PRCInspectionTest >> testInspectorIconFallsBackToObject [
	| original proxy selectors |

	self deny: (Smalltalk globals includesKey: #PRCInspectionMissingRemoteClass).
	original := (client environment at: #ProtoObject) new.
	proxy := self inspectionProxy: original withClassName: 'PRCInspectionMissingRemoteClass'.
	selectors := self recordInspectionInvocations.
	self assert: proxy prcInspectionClass identicalTo: Object.
	self assert: proxy inspectorIconName equals: Object systemIconName.
	self deny: (selectors includes: 'inspectorIconName')
]

{ #category : 'tests' }
PRCInspectionTest >> testInspectorIconUsesLocalClassWithoutConnection [
	| proxy |

	{ OrderedCollection. Announcement. Exception. PackageTag } do: [ :each |
		proxy := self
			disconnectedInspectionProxyForClassNamed: each name asString
			kind: nil.
		self assert: proxy inspectorIconName equals: each systemIconName ]
]

{ #category : 'tests' }
PRCInspectionTest >> testInspectorIconUsesNearestLocalSuperclass [
	| original proxy selectors |

	self deny: (Smalltalk globals includesKey: #PRCInspectionMissingRemoteClass).
	original := (client environment at: #OrderedCollection) new.
	proxy := self inspectionProxy: original withClassName: 'PRCInspectionMissingRemoteClass'.
	selectors := self recordInspectionInvocations.
	self assert: proxy prcInspectionClass identicalTo: SequenceableCollection.
	self assert: proxy inspectorIconName equals: SequenceableCollection systemIconName.
	self deny: (selectors includes: 'inspectorIconName')
]

{ #category : 'tests' }
PRCInspectionTest >> testLocalPragmaInspectionSelectorsHaveProxyPolicies [

	self assert: (PRCRemoteObject proxyProtocolSelectors includes: #inspectionPragmasContext:).
	self assert: (PRCRemoteMethod proxyProtocolSelectors includes: #hasPragmas)
]

{ #category : 'tests' }
PRCInspectionTest >> testLocalRendererSelectorsHaveProxyPolicies [

	#(#inspectionAST: #inpectionIr:) do: [ :each |
		self assert: (PRCRemoteObject proxyProtocolSelectors includes: each) ]
]

{ #category : 'tests' }
PRCInspectionTest >> testMetaclassInspectorIconUsesLocalClassWithoutConnection [
	| proxy |

	proxy := self
		disconnectedInspectionProxyForClassNamed: 'OrderedCollection'
		kind: 'metaclass'.
	self assert: proxy inspectorIconName equals: Metaclass systemIconName
]

{ #category : 'tests' }
PRCInspectionTest >> testMetaclassProxyUsesTheMetaclassPanels [
	| proxy titles |
	proxy := ( client environment at: #OrderedCollection ) classSide.
	titles := ( proxy inspectionContexts collect: [ :each | each title ] ) asSortedCollection asArray.
	self assert: titles equals: ( self expectedTitlesFrom: OrderedCollection class )
]

{ #category : 'tests' }
PRCInspectionTest >> testMethodASTPresenterStaysLocal [
	| proxy node selectors presenter exports |

	proxy := (client environment at: #OrderedCollection) compiledMethodAt: #add:.
	node := proxy sourceNode.
	selectors := self recordInspectionInvocations.
	exports := client exportedCount.
	presenter := self inspectionPresenterFor: proxy titled: 'AST'.
	self assert: presenter class identicalTo: PulsarApplication running backend treeClass.
	self assert: presenter roots first identicalTo: node.
	self deny: node children isEmpty.
	self deny: (presenter display value: node) isEmpty.
	self assert: client exportedCount equals: exports.
	self deny: (selectors includes: 'inspectionAST:')
]

{ #category : 'tests' }
PRCInspectionTest >> testMethodFacadeASTAndIRPresentersStayLocal [
	| proxy facade selectors tree code exports |

	proxy := (client environment at: #OrderedCollection) compiledMethodAt: #add:.
	facade := PRCRemoteMethod on: nil remote: proxy.
	selectors := self recordInspectionInvocations.
	exports := client exportedCount.
	tree := self inspectionPresenterFor: facade titled: 'AST'.
	code := self inspectionPresenterFor: facade titled: 'IR'.
	self assert: tree class identicalTo: PulsarApplication running backend treeClass.
	self assert: tree roots first identicalTo: proxy sourceNode.
	self assert: code class identicalTo: SpCodePresenter.
	self assert: code text asString equals: proxy sourceNode ir longPrintString trimBoth.
	self assert: client exportedCount equals: exports.
	self deny: (selectors includes: 'inspectionAST:').
	self deny: (selectors includes: 'inpectionIr:')
]

{ #category : 'tests' }
PRCInspectionTest >> testMethodFacadeSourcePresenterStaysLocal [
	| proxy facade selectors presenter exports |

	proxy := (client environment at: #OrderedCollection) compiledMethodAt: #add:.
	facade := PRCRemoteMethod on: proxy remote: proxy.
	selectors := self recordInspectionInvocations.
	exports := client exportedCount.
	presenter := self inspectionPresenterFor: facade titled: 'Method Source'.
	self assert: presenter class identicalTo: SpCodePresenter.
	self assert: presenter text asString equals: proxy sourceCode.
	self assert: presenter interactionModel method identicalTo: facade.
	self assert: client exportedCount equals: exports.
	self deny: (selectors includes: 'inspectionSource:')
]

{ #category : 'tests' }
PRCInspectionTest >> testMethodHasPragmasIsComputedLocally [
	| methodProxy selectors |

	methodProxy := (client environment at: #CompiledMethod) compiledMethodAt: #pragmas.
	methodProxy := PRCRemoteMethod on: nil remote: methodProxy.
	selectors := self recordInspectionInvocations.
	self assert: methodProxy hasPragmas.
	self assert: (selectors includes: 'pragmas').
	self deny: (selectors includes: 'hasPragmas')
]

{ #category : 'tests' }
PRCInspectionTest >> testMethodIRPresenterStaysLocal [
	| proxy selectors presenter exports |

	proxy := (client environment at: #OrderedCollection) compiledMethodAt: #add:.
	selectors := self recordInspectionInvocations.
	exports := client exportedCount.
	presenter := self inspectionPresenterFor: proxy titled: 'IR'.
	self assert: presenter class identicalTo: SpCodePresenter.
	self assert: presenter text asString equals: proxy sourceNode ir longPrintString trimBoth.
	self assert: client exportedCount equals: exports.
	self assert: (selectors includes: 'sourceNode').
	self deny: (selectors includes: 'inpectionIr:')
]

{ #category : 'tests' }
PRCInspectionTest >> testMethodInspectorHidesPragmasWithoutPeerHelper [
	| methodProxy selectors contexts titles |

	methodProxy := (client environment at: #OrderedCollection) compiledMethodAt: #add:.
	self assert: (PRCRemoteObject localClassOf: methodProxy) identicalTo: PRCRemoteObject.
	selectors := self recordInspectionInvocations.
	contexts := methodProxy inspectionContexts.
	titles := contexts collect: [ :each | each title ].
	self deny: (titles includes: 'Pragmas').
	self deny: (titles includes: 'Items').
	self deny: (contexts anySatisfy: [ :each | each isKindOf: StErrorContext ]).
	self assert: (selectors includes: 'pragmas').
	self deny: (selectors includes: 'hasPragmas')
]

{ #category : 'tests' }
PRCInspectionTest >> testMethodInspectorShowsPragmasWithoutPeerHelper [
	| methodProxy selectors contexts titles |

	methodProxy := (client environment at: #CompiledMethod) compiledMethodAt: #pragmas.
	self assert: (PRCRemoteObject localClassOf: methodProxy) identicalTo: PRCRemoteObject.
	selectors := self recordInspectionInvocations.
	contexts := methodProxy inspectionContexts.
	titles := contexts collect: [ :each | each title ].
	self assert: (titles includes: 'Pragmas').
	self deny: (contexts anySatisfy: [ :each | each isKindOf: StErrorContext ]).
	self assert: (selectors includes: 'pragmas').
	self deny: (selectors includes: 'hasPragmas')
]

{ #category : 'tests' }
PRCInspectionTest >> testMethodProxyUsesTheCompiledMethodPanels [
	| proxy titles |
	proxy := ( client environment at: #OrderedCollection ) compiledMethodAt: #add:.
	titles := ( proxy inspectionContexts collect: [ :each | each title ] ) asSortedCollection asArray.
	self assert: titles equals: ( self expectedTitlesFrom: ( OrderedCollection methodDictionary at: #add: ) )
]

{ #category : 'tests' }
PRCInspectionTest >> testMethodSourcePresenterStaysLocal [
	| proxy selectors presenter exports |

	proxy := (client environment at: #OrderedCollection) compiledMethodAt: #add:.
	selectors := self recordInspectionInvocations.
	exports := client exportedCount.
	presenter := self inspectionPresenterFor: proxy titled: 'Method Source'.
	self assert: presenter class identicalTo: SpCodePresenter.
	self assert: presenter text asString equals: proxy sourceCode.
	self assert: presenter interactionModel method identicalTo: proxy.
	self assert: client exportedCount equals: exports.
	self deny: (selectors includes: 'inspectionSource:')
]

{ #category : 'tests' }
PRCInspectionTest >> testMethodWithoutPragmasIsComputedLocally [
	| methodProxy selectors |

	methodProxy := (client environment at: #OrderedCollection) compiledMethodAt: #add:.
	methodProxy := PRCRemoteMethod on: nil remote: methodProxy.
	selectors := self recordInspectionInvocations.
	self deny: methodProxy hasPragmas.
	self assert: (selectors includes: 'pragmas').
	self deny: (selectors includes: 'hasPragmas')
]

{ #category : 'tests' }
PRCInspectionTest >> testPanelContextsAreConfiguredLocally [
	| proxy meta |
	proxy := client environment at: #OrderedCollection.
	meta := proxy inspectionContexts detect: [ :each | each title = 'Meta' ].
	self deny: meta hasEvaluator.
	self assert: ( PRCRemoteObject includesSelector: #evaluatorInitialText: )
]

{ #category : 'tests' }
PRCInspectionTest >> testRemoteMethodIsItsOwnFacade [
	self assert: ( PRCRemoteMethod methodDictionary includesKey: #method ).
	self assert: ( PRCRemoteMethod proxyProtocolSelectors includes: #method )
]

{ #category : 'tests' }
PRCInspectionTest >> testRemoteReferencesUseThePeerNavigation [
	| proxy rows |
	proxy := client environment at: #OrderedCollection.
	rows := proxy prcReferenceRows.
	self deny: rows isEmpty.
	self assert: ( rows allSatisfy: [ :each | each size = 3 ] ).
	self assert: ( rows allSatisfy: [ :each | each third = 'instance' or: [ each third = 'class' ] ] )
]
