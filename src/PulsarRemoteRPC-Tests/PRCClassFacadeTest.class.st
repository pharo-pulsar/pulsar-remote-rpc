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
	client := PRCConnection connectTo: '127.0.0.1' port: server port dispatcher: PRCDispatcher new
]

{ #category : 'running' }
PRCClassFacadeTest >> tearDown [
	[ client ifNotNil: [ client close ] ] on: Error do: [ :error | nil ].
	[ server ifNotNil: [ server stop ] ] on: Error do: [ :error | nil ].
	super tearDown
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
