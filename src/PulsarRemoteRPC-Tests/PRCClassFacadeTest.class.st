"
Tests for the local class facade built from a peer class catalog.

The facade is the seam that keeps completion and styling local while the class data stays authoritative in the owning image: one catalog fetch per class, then selectors, variables, package scoping and a local compiler are answered without touching the wire.
"
Class {
	#name : 'PRCClassFacadeTest',
	#superclass : 'TestCase',
	#instVars : [
		'server',
		'client'
	],
	#category : 'PulsarRemoteRPC-Tests',
	#package : 'PulsarRemoteRPC-Tests'
}

{ #category : 'private' }
PRCClassFacadeTest >> remoteCollectionInstance [
	^ ( client environment at: #OrderedCollection ) new
]

{ #category : 'running' }
PRCClassFacadeTest >> setUp [
	super setUp.
	server := PRCServer new.
	server startOnPort: 0.
	client := PRCConnection connectTo: '127.0.0.1' port: server port dispatcher: PRCDispatcher new.
	client autoDebugFailures: false.
	client prefetchEnabled: false
]

{ #category : 'running' }
PRCClassFacadeTest >> tearDown [
	[ client ifNotNil: [ client close ] ] on: Error do: [ :error | nil ].
	[ server ifNotNil: [ server stop ] ] on: Error do: [ :error | nil ].
	super tearDown
]

{ #category : 'tests' }
PRCClassFacadeTest >> testCatalogCacheLifecycleServesStaleAndRefreshes [
	| object facade |
	object := self remoteCollectionInstance.
	facade := object class.
	self deny: facade prcHasCatalog.
	facade prcCatalog.
	self assert: facade prcHasCatalog.
	self deny: facade prcIsCatalogExpired.
	client catalogTtlMilliseconds: -1.
	self assert: facade prcIsCatalogExpired.
	facade prcRefreshCatalog.
	self assert: facade prcHasCatalog
]

{ #category : 'tests' }
PRCClassFacadeTest >> testCatalogFailureDegradesToEmptyCatalog [
	"A peer that cannot answer Class.catalog leaves completion local and empty instead of faulting."
	| object facade |
	object := self remoteCollectionInstance.
	facade := object class.
	facade prcCatalog.
	client close.
	self shouldnt: [ facade prcRefreshCatalog ] raise: Error.
	self assert: facade selectors isEmpty
]

{ #category : 'tests' }
PRCClassFacadeTest >> testClassChangesInvalidateTheEnvironmentMirror [
	| fixture created |
	fixture := client environment at: #PRCObjectFixture.
	fixture selectors.
	self deny: ( fixture hasBindingThatBeginsWith: 'PRCEnvProbe' ).
	[ created := fixture createProbeClassNamed: 'PRCEnvProbeClass'.
	  self assert: ( self waitUntil: [ fixture hasBindingThatBeginsWith: 'PRCEnvProbe' ] ) ]
		ensure: [ [ fixture removeProbeClassNamed: 'PRCEnvProbeClass' ] on: Error do: [ :error | nil ] ].
	self assert: ( self waitUntil: [ ( fixture hasBindingThatBeginsWith: 'PRCEnvProbe' ) not ] )
]

{ #category : 'tests' }
PRCClassFacadeTest >> testEnvironmentMirrorStaysLocalAfterWarmUp [
	| facade before after bindings |
	facade := client environment at: #OrderedCollection.
	facade selectors.
	facade hasBindingThatBeginsWith: 'Obje'.
	bindings := facade prcEnvironmentBindings.
	before := server sessions first exportedCount.
	self assert: ( facade hasBindingThatBeginsWith: 'Obje' ).
	self deny: ( facade hasBindingThatBeginsWith: 'ZZZ' ).
	after := server sessions first exportedCount.
	self assert: after equals: before.
	self assert: ( facade prcEnvironmentBindings ) identicalTo: bindings
]

{ #category : 'tests' }
PRCClassFacadeTest >> testExplicitRefreshSeesARemoteMethodChange [
	"The peer class stays authoritative: an explicit refresh picks up a method compiled after the catalog was cached."
	| classProxy facade |
	classProxy := client environment at: #PRCObjectFixture.
	facade := classProxy.
	self assert: ( PRCRemoteObject localClassOf: facade ) equals: PRCRemoteClass.
	facade selectors.
	self deny: ( facade selectors includes: #prcRefreshProbe ).
	[ classProxy compile: 'prcRefreshProbe ^ 1' classified: 'accessing'.
	  facade prcRefreshCatalog.
	  self assert: ( facade selectors includes: #prcRefreshProbe ) ]
		ensure: [ classProxy removeSelector: #prcRefreshProbe. facade prcRefreshCatalog ].
	self deny: ( facade selectors includes: #prcRefreshProbe )
]

{ #category : 'tests' }
PRCClassFacadeTest >> testHasBindingThatBeginsWithFindsClassAndPoolBindings [
	| facade classVarPrefix poolPrefix |
	facade := client environment at: #AbstractWorldRenderer.
	classVarPrefix := ( AbstractWorldRenderer classVarNames first asString copyFrom: 1 to: 3 ).
	self assert: ( facade hasBindingThatBeginsWith: classVarPrefix ).
	self assert: ( facade hasBindingThatBeginsWith: classVarPrefix )
		equals: ( AbstractWorldRenderer hasBindingThatBeginsWith: classVarPrefix ).
	facade := client environment at: #AeHbBuffer.
	poolPrefix := ( AeHbBuffer sharedPools first classVarNames first asString copyFrom: 1 to: 3 ).
	self assert: ( facade hasBindingThatBeginsWith: poolPrefix ).
	self assert: ( facade hasBindingThatBeginsWith: poolPrefix )
		equals: ( AeHbBuffer hasBindingThatBeginsWith: poolPrefix )
]

{ #category : 'tests' }
PRCClassFacadeTest >> testHasBindingThatBeginsWithMatchesTheLocalClass [
	"The remote class is the same image in loopback: the facade must answer exactly like the real class."
	| facade prefixes |
	facade := client environment at: #OrderedCollection.
	facade selectors.
	prefixes := #( '' 'arr' 'fir' 'sele' 'Obje' 'sel' 'sup' 'ZZZ' 'Smal' ).
	prefixes do: [ :prefix |
		self assert: ( facade hasBindingThatBeginsWith: prefix )
			equals: ( OrderedCollection hasBindingThatBeginsWith: prefix ) ]
]

{ #category : 'tests' }
PRCClassFacadeTest >> testMetaclassBindingLookupMatchesInstanceSide [
	| classFacade metaFacade |
	classFacade := client environment at: #OrderedCollection.
	metaFacade := classFacade class.
	#( 'arr' 'sel' 'Obje' 'ZZZ' ) do: [ :prefix |
		self assert: ( metaFacade hasBindingThatBeginsWith: prefix )
			equals: ( classFacade hasBindingThatBeginsWith: prefix ) ]
]

{ #category : 'tests' }
PRCClassFacadeTest >> testMethodChangesInvalidateTheClassCatalog [
	"A method compiled at the peer is visible without an explicit refresh."
	| fixture |
	fixture := client environment at: #PRCObjectFixture.
	fixture selectors.
	self deny: ( fixture selectors includes: #prcPushProbe ).
	[ fixture compile: 'prcPushProbe ^ 1' classified: 'accessing'.
	  self assert: ( self waitUntil: [ fixture selectors includes: #prcPushProbe ] ) ]
		ensure: [ [ fixture removeSelector: #prcPushProbe ] on: Error do: [ :error | nil ] ]
]

{ #category : 'tests' }
PRCClassFacadeTest >> testPlainClassProxyIsUpgradedToFacade [
	"A peer that does not tag class references still yields a usable local facade."
	| facade plain upgraded |
	facade := client environment at: #OrderedCollection.
	plain := PRCRemoteObject on: client reference: facade prcReference.
	self assert: ( PRCRemoteObject localClassOf: plain ) equals: PRCRemoteObject.
	upgraded := client facadeForProxy: plain.
	self assert: ( PRCRemoteObject localClassOf: upgraded ) equals: PRCRemoteClass.
	self assert: upgraded name equals: #OrderedCollection
]

{ #category : 'tests' }
PRCClassFacadeTest >> testPrefetchIgnoresObjectsThatAreNotClassFacades [
	"Prefetch must never send catalog messages to a forwarded proxy: only local class facades have that protocol."
	client prefetchEnabled: true.
	self shouldnt: [ client prefetchCatalogFor: 42 ] raise: Error
]

{ #category : 'tests' }
PRCClassFacadeTest >> testPrefetchWarmsTheClassCatalogInBackground [
	"A facade created for tooling warms its catalog off the keystroke path."
	| object facade |
	client prefetchEnabled: true.
	object := self remoteCollectionInstance.
	facade := object class.
	40 timesRepeat: [ facade prcHasCatalog ifFalse: [ ( Delay forMilliseconds: 25 ) wait ] ].
	self assert: facade prcHasCatalog
]

{ #category : 'tests' }
PRCClassFacadeTest >> testProxyClassAnswersACachedLocalFacade [
	| object facade meta |
	object := self remoteCollectionInstance.
	facade := object class.
	self assert: ( PRCRemoteObject localClassOf: facade ) equals: PRCRemoteClass.
	self assert: facade name equals: 'OrderedCollection'.
	self deny: facade isMeta.
	self assert: ( object class ) identicalTo: facade.
	meta := facade class.
	self assert: ( PRCRemoteObject localClassOf: meta ) equals: PRCRemoteClass.
	self assert: meta name equals: 'OrderedCollection class'.
	self assert: meta isMeta
]

{ #category : 'tests' }
PRCClassFacadeTest >> testRemoteClassCatalogStaysLocal [
	"Selectors, variables and test-class detection come from the cached catalog: no exports after the facade exists."
	| object facade before after |
	object := self remoteCollectionInstance.
	facade := object class.
	before := server sessions first exportedCount.
	self assert: ( facade selectors includes: #addLast: ).
	self assert: ( facade instVarNames includes: #array ).
	self assert: ( facade allInstVarNames includes: #array ).
	self assert: ( facade classVarNames isEmpty ).
	self deny: facade isTestCase.
	after := server sessions first exportedCount.
	self assert: after equals: before
]

{ #category : 'tests' }
PRCClassFacadeTest >> testRemoteClassCompilerIsLocal [
	"The compile context stays in this image: a local OpalCompiler and a local parse tree."
	| object facade before after compiler ast |
	object := self remoteCollectionInstance.
	facade := object class.
	facade selectors.
	before := server sessions first exportedCount.
	compiler := facade compiler.
	self assert: ( compiler isKindOf: OpalCompiler ).
	self deny: ( PRCRemoteObject isProxy: compiler ).
	ast := compiler source: 'self addLast: 1'; isScripting: true; parse.
	self deny: ( PRCRemoteObject isProxy: ast ).
	after := server sessions first exportedCount.
	self assert: after equals: before
]

{ #category : 'tests' }
PRCClassFacadeTest >> testRemoteClassUnknownSelectorStillForwards [
	"The facade is a proxy first and a catalog second: selectors outside the local surface still reach the owning image."
	| facade comment |
	facade := self remoteCollectionInstance class.
	comment := facade comment.
	self assert: ( comment isNil or: [ comment isKindOf: String ] )
]

{ #category : 'tests' }
PRCClassFacadeTest >> testRemoteClassVariableBindings [
	| oc atz aas ast seconds global |
	oc := client environment at: #OrderedCollection.
	self assert: ( oc lookupVar: #array ) isInstanceVariable.
	self assert: ( ( oc lookupVar: #array ) styleNameIn: nil ) equals: #instVar.
	self assert: ( oc hasBindingOf: #array ).
	self assert: ( oc lookupVar: #doesNotExist ) isNil.
	atz := client environment at: #AbstractTimeZone.
	self assert: ( ( atz lookupVar: #SecondsInDay ) styleNameIn: nil ) equals: #poolConstant.
	aas := client environment at: #AbstractAnnouncementSubscription.
	self assert: ( ( aas lookupVar: #ShouldForkDelivery ) styleNameIn: nil ) equals: #classVar.
	ast := OpalCompiler new
		class: atz;
		source: 'value ^ SecondsInDay + Object';
		options: #( +optionParseErrors +optionSkipSemanticWarnings );
		parse.
	seconds := ast variableNodes detect: [ :each | each name asString = 'SecondsInDay' ].
	global := ast variableNodes detect: [ :each | each name asString = 'Object' ].
	self assert: seconds styleName equals: #poolConstant.
	self assert: global styleName equals: #globalVar
]

{ #category : 'private' }
PRCClassFacadeTest >> waitUntil: aBlock [
	40 timesRepeat: [
		aBlock value ifTrue: [ ^ true ].
		( Delay forMilliseconds: 50 ) wait ].
	^ aBlock value
]
