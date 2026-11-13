"
A headless reproduction of the autocomplete pipeline that the inspector evaluator installs for an inspected object.

The pipeline is built from the real completion classes: an SpCodeObjectInteractionModel over the inspected object, a GtkCodeCompletionEngine fed from its behavior, and a GtkPharoSourceCompletionProvider. The provider computation runs without a widget or a GTK run loop, so the model contract stays testable in the normal suite.

The class covers two contracts: completion for a local class produces entries, and completion for an object owned by another image stays local instead of driving the peer. Remote targets currently fail through the remote collection guard; testCompletionOnRemoteClassStaysLocal states the expected behavior and reproduces that failure.
"
Class {
	#name : 'PRCCompletionProxyTest',
	#superclass : 'TestCase',
	#instVars : [
		'server',
		'client'
	],
	#category : 'PulsarRemoteRPC-Tests',
	#package : 'PulsarRemoteRPC-Tests'
}

{ #category : 'private' }
PRCCompletionProxyTest >> completionEntriesOn: anObject source: aString [
	"Build the completion pipeline the inspector evaluator installs: a code interaction
	 model over the inspected object, a GtkCodeCompletionEngine fed from its behavior,
	 and the GTK source completion provider. The provider is a GTK object, so creation
	 and use happen on the GTK main loop thread."
	| model word |
	word := aString copyAfterLast: Character space.
	model := SpCodeObjectInteractionModel on: anObject.
	^ self withGtkThread: [
		| provider |
		provider := GtkPharoSourceCompletionProvider new.
		provider completionEngine: ( GtkCodeCompletionEngine new
			scripting: model isScripting;
			doItRequestor: model;
			doItContext: model doItContext;
			completionClass: model selectedClassOrMetaClass;
			yourself ).
		provider completionEntriesFor: word in: aString position: aString size ]
]

{ #category : 'private' }
PRCCompletionProxyTest >> remoteCollectionInstance [
	"Answer a fresh proxy for an OrderedCollection owned by the peer image."
	^ ( client environment at: #OrderedCollection ) new
]

{ #category : 'running' }
PRCCompletionProxyTest >> setUp [
	super setUp.
	server := PRCServer new.
	server startOnPort: 0.
	client := PRCConnection connectTo: '127.0.0.1' port: server port dispatcher: PRCDispatcher new.
	client autoDebugFailures: false.
	client prefetchEnabled: false
]

{ #category : 'running' }
PRCCompletionProxyTest >> tearDown [
	[ client ifNotNil: [ client close ] ] on: Error do: [ :error | nil ].
	[ server ifNotNil: [ server stop ] ] on: Error do: [ :error | nil ].
	super tearDown
]

{ #category : 'tests' }
PRCCompletionProxyTest >> testCompletionContextIsReusedForGrowingPrefixes [
	"The provider builds once for a growing token and only refilters afterwards."
	| built sizes |
	built := nil.
	sizes := self withGtkThread: [ | model engine provider a b c |
		model := SpCodeObjectInteractionModel on: ( OrderedCollection with: 1 ).
		engine := GtkCodeCompletionEngine new
			scripting: model isScripting;
			doItRequestor: model;
			doItContext: model doItContext;
			completionClass: model selectedClassOrMetaClass;
			yourself.
		provider := GtkPharoSourceCompletionProvider new.
		provider completionEngine: engine.
		a := ( provider completionEntriesFor: 'se' in: 'self se' position: 7 ) size.
		b := ( provider completionEntriesFor: 'sel' in: 'self sel' position: 8 ) size.
		c := ( provider completionEntriesFor: 'sele' in: 'self sele' position: 9 ) size.
		built := provider completionBuildCount.
		{ a . b . c } ].
	self assert: built equals: 1.
	self assert: ( sizes allSatisfy: [ :each | each > 0 ] )
]

{ #category : 'tests' }
PRCCompletionProxyTest >> testCompletionOnLocalClassProducesEntries [
	"Baseline: the headless harness really drives HeuristicCompletion for a local class."
	| entries |
	entries := self completionEntriesOn: ( OrderedCollection with: 1 ) source: 'self sele'.
	self deny: entries isEmpty.
	self assert: ( entries anySatisfy: [ :each | each contents asString = 'select:' ] )
]

{ #category : 'tests' }
PRCCompletionProxyTest >> testCompletionOnRemoteClassStaysLocal [
	"Autocomplete inside a remote inspector must use the peer class data but run in this
	 image. The class facade answers selectors and variables from one catalog, and the
	 heuristics then iterate local data only.

	 Warm the facade first: the first answer to class and the catalog fetch are the only
	 wire calls; every later completion must add no export at all."
	| object facade entries before after |
	object := self remoteCollectionInstance.
	facade := object class.
	facade selectors.
	facade allSuperclasses.
	facade package.
	facade isTestCase.
	before := server sessions first exportedCount.
	entries := self completionEntriesOn: object source: 'self addLas'.
	after := server sessions first exportedCount.
	self deny: entries isEmpty.
	self assert: ( entries anySatisfy: [ :each | each contents asString = 'addLast:' ] ).
	self assert: after equals: before
]

{ #category : 'private' }
PRCCompletionProxyTest >> withGtkThread: aBlock [
	"GTK objects must be created and used on the GTK main loop thread. Delegate through GRunLoop so the work runs there, and wait with a bound so a broken interaction fails the test instead of hanging it. Headless images without a run loop execute the block directly."
	| runLoop done result failure |
	runLoop := [ GRunLoop current ] on: Exception do: [ :error | nil ].
	runLoop ifNil: [ ^ aBlock value ].
	done := Semaphore new.
	result := nil.
	failure := nil.
	[ [ [ result := GRunLoop defer: [ aBlock value ] ]
		on: Exception do: [ :error | failure := error ] ]
		ensure: [ done signal ] ] fork.
	( done waitTimeoutMilliseconds: 15000 ) ifTrue: [
		self error: 'GTK completion did not finish within 15 seconds' ].
	failure ifNotNil: [ :error | error signal ].
	^ result
]
