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
	self deny: facade hasCatalog.
	facade catalog.
	self assert: facade hasCatalog.
	self deny: facade isCatalogExpired.
	client catalogTtlMilliseconds: -1.
	self assert: facade isCatalogExpired.
	facade refreshCatalog.
	self assert: facade hasCatalog
]

{ #category : 'tests' }
PRCClassFacadeTest >> testCatalogFailureDegradesToEmptyCatalog [
	"A peer that cannot answer Class.catalog leaves completion local and empty instead of faulting."
	| object facade |
	object := self remoteCollectionInstance.
	facade := object class.
	facade catalog.
	client close.
	self shouldnt: [ facade refreshCatalog ] raise: Error.
	self assert: facade selectors isEmpty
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
	  facade refreshCatalog.
	  self assert: ( facade selectors includes: #prcRefreshProbe ) ]
		ensure: [ classProxy removeSelector: #prcRefreshProbe. facade refreshCatalog ].
	self deny: ( facade selectors includes: #prcRefreshProbe )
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
	40 timesRepeat: [ facade hasCatalog ifFalse: [ ( Delay forMilliseconds: 25 ) wait ] ].
	self assert: facade hasCatalog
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
	self assert: ( PRCRemoteObject localClassOf: compiler ) equals: OpalCompiler.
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
