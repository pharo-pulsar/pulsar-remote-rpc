"
Tests for evaluating source text against a remote object.

The inspector evaluator compiles source locally for parsing, but execution must happen in the owning image: a compiled method cannot cross. These tests exercise the remote compiler path and its result semantics (leaves copied, objects referenced), compile errors through the failBlock, and the print-it description.
"
Class {
	#name : 'PRCEvaluatorTest',
	#superclass : 'TestCase',
	#instVars : [
		'server',
		'client'
	],
	#category : 'PulsarRemoteRPC-Tests',
	#package : 'PulsarRemoteRPC-Tests'
}

{ #category : 'private' }
PRCEvaluatorTest >> compilerOn: anObject [
	^ ( SpCodeObjectInteractionModel on: anObject ) compiler
]

{ #category : 'private' }
PRCEvaluatorTest >> remoteCollection [
	^ ( client environment at: #OrderedCollection ) new
]

{ #category : 'running' }
PRCEvaluatorTest >> setUp [
	super setUp.
	server := PRCServer new.
	server startOnPort: 0.
	client := PRCConnection connectTo: '127.0.0.1' port: server port dispatcher: PRCDispatcher new.
	client autoDebugFailures: false.
	client prefetchEnabled: false
]

{ #category : 'running' }
PRCEvaluatorTest >> tearDown [
	[ client ifNotNil: [ client close ] ] on: Error do: [ :error | nil ].
	[ server ifNotNil: [ server stop ] ] on: Error do: [ :error | nil ].
	super tearDown
]

{ #category : 'tests' }
PRCEvaluatorTest >> testCompilationErrorsUseTheFailBlock [
	| collection compiler failed |
	collection := self remoteCollection.
	compiler := self compilerOn: collection.
	failed := false.
	compiler failBlock: [ :error | failed := true. #handled ].
	self assert: ( compiler source: 'self 1 +'; evaluate ) equals: #handled.
	self assert: failed
]

{ #category : 'tests' }
PRCEvaluatorTest >> testEvaluateWithErrorsDoExecutesLocally [
	| compiler result |
	compiler := OpalCompiler new.
	compiler isScripting: true; source: '1 + 2'.
	result := compiler evaluateWithErrorsDo: [ :notice | self fail: 'unexpected compilation error' ].
	self assert: result equals: 3
]

{ #category : 'tests' }
PRCEvaluatorTest >> testEvaluateWithErrorsDoReportsCompilationErrors [
	| compiler failed |
	compiler := OpalCompiler new.
	compiler isScripting: true; source: '1 +'.
	failed := nil.
	compiler evaluateWithErrorsDo: [ :notice | failed := notice ].
	self assert: failed notNil
]

{ #category : 'tests' }
PRCEvaluatorTest >> testEvaluatesAtTheRemoteReceiver [
	"The source executes where the object lives, not through a transferred compiled method."
	| collection compiler |
	collection := self remoteCollection.
	compiler := self compilerOn: collection.
	self assert: ( compiler source: 'self size'; evaluate ) equals: 0.
	self assert: ( compiler source: 'self add: 42'; evaluate ) equals: 42.
	self assert: ( compiler source: 'self size'; evaluate ) equals: 1
]

{ #category : 'tests' }
PRCEvaluatorTest >> testEvaluationReturnsTheRemoteObjectItself [
	"An object result is one reference, not a copied container snapshot."
	| collection result |
	collection := self remoteCollection.
	result := ( self compilerOn: collection ) source: 'self'; evaluate.
	self assert: ( PRCRemoteObject isProxy: result ).
	self assert: result prcReference identifier equals: collection prcReference identifier
]

{ #category : 'tests' }
PRCEvaluatorTest >> testLocalReceiversKeepLocalEvaluation [
	"Non proxy receivers must not take the remote path."
	| result |
	result := OrderedCollection compiler source: '1 + 2'; evaluate.
	self assert: result equals: 3
]

{ #category : 'tests' }
PRCEvaluatorTest >> testLocallyCompiledMethodsAreRefused [
	"The old path must fail locally with a clear message instead of a peer primitive crash."
	self should: [ self remoteCollection withArgs: #() executeMethod: ( Object >> #yourself ) ] raise: PRCInvalidTargetError
]

{ #category : 'tests' }
PRCEvaluatorTest >> testRemoteEvaluationUsesTheErrorsBlock [
	| collection compiler result failed |
	collection := self remoteCollection.
	compiler := self compilerOn: collection.
	result := compiler source: 'self size'; evaluateWithErrorsDo: [ :error | self fail: 'unexpected compilation error' ].
	self assert: result equals: 0.
	compiler source: 'self 1 +'.
	failed := nil.
	compiler evaluateWithErrorsDo: [ :error | failed := error ].
	self assert: failed notNil
]

{ #category : 'tests' }
PRCEvaluatorTest >> testRemotePrintStringMatchesThePeerDescription [
	| collection |
	collection := self remoteCollection.
	self assert: collection printString equals: OrderedCollection new printString
]
