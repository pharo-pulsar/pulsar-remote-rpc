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
PRCInspectionTest >> expectedTitlesFrom: anInspectedObject [
	"Titles the stock inspector shows for that local object, including panel activation."
	^ ( ( StInspectionCollector on: anInspectedObject ) collectInspectionContexts collect: [ :each | each title ] ) asSortedCollection asArray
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
PRCInspectionTest >> testInactiveMethodPanelsAreHidden [
	| methodProxy titles |
	methodProxy := ( client environment at: #OrderedCollection ) compiledMethodAt: #add:.
	titles := methodProxy inspectionContexts collect: [ :each | each title ].
	self deny: ( titles includes: 'Items' ).
	self deny: ( titles includes: 'Pragmas' )
]

{ #category : 'tests' }
PRCInspectionTest >> testMetaclassProxyUsesTheMetaclassPanels [
	| proxy titles |
	proxy := ( client environment at: #OrderedCollection ) classSide.
	titles := ( proxy inspectionContexts collect: [ :each | each title ] ) asSortedCollection asArray.
	self assert: titles equals: ( self expectedTitlesFrom: OrderedCollection class )
]

{ #category : 'tests' }
PRCInspectionTest >> testMethodProxyUsesTheCompiledMethodPanels [
	| proxy titles |
	proxy := ( client environment at: #OrderedCollection ) compiledMethodAt: #add:.
	titles := ( proxy inspectionContexts collect: [ :each | each title ] ) asSortedCollection asArray.
	self assert: titles equals: ( self expectedTitlesFrom: ( OrderedCollection methodDictionary at: #add: ) )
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
