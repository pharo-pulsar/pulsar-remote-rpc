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
	 and the GTK source completion provider. The provider computation is pure model
	 code, so it runs headless."
	| model provider |
	model := SpCodeObjectInteractionModel on: anObject.
	provider := GtkPharoSourceCompletionProvider new.
	provider completionEngine: ( GtkCodeCompletionEngine new
		scripting: model isScripting;
		doItRequestor: model;
		doItContext: model doItContext;
		completionClass: model selectedClassOrMetaClass;
		yourself ).
	^ provider completionEntriesFor: 'sele' in: aString position: aString size
]

{ #category : 'private' }
PRCCompletionProxyTest >> remoteFixtureInstance [
	"Answer a fresh proxy for an instance of the fixture class living in the peer image."
	^ ( client environment at: #PRCObjectFixture ) new
]

{ #category : 'running' }
PRCCompletionProxyTest >> setUp [
	super setUp.
	server := PRCServer new.
	server startOnPort: 0.
	client := PRCConnection connectTo: '127.0.0.1' port: server port dispatcher: PRCDispatcher new
]

{ #category : 'running' }
PRCCompletionProxyTest >> tearDown [
	[ client ifNotNil: [ client close ] ] on: Error do: [ :error | nil ].
	[ server ifNotNil: [ server stop ] ] on: Error do: [ :error | nil ].
	super tearDown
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
	"Autocomplete inside a remote inspector must not drive the peer.

	 Today the interaction model answers 'self object class', which forwards to the
	 home image; HeuristicCompletion then parses with the proxied compiler and
	 iterates remote collections with local blocks, which the collection guard
	 refuses with a PRCRemoteError ('blocks cannot cross the wire'). Inside the GTK
	 completion callback that failure never completes the GTask, so the completion
	 popup stalls.

	 Expected after the fix: local completion fallback and no new exports."
	| entries before after |
	before := server sessions first exportedCount.
	entries := self completionEntriesOn: self remoteFixtureInstance source: 'self sele'.
	after := server sessions first exportedCount.
	self deny: entries isEmpty.
	self assert: after equals: before
]
