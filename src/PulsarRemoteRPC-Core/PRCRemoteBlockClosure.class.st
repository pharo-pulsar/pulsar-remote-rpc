"
The proxy form a block closure takes when it crosses a Pulsar RPC connection: the closure itself — its code, its home frame, its non-local return targets — stays in the owning image, and only a reference travels. This class exists because a proxied block can do nothing useful locally; everything meaningful about it happens by going back to the owner.

Invoking the proxy performs a typed `Block.invoke` request served by PRCBlockService in the owning image rather than forwarding a generic send: a remote block is invoked, not sent arbitrary messages. Arguments and results transfer like any other RPC values — literal-closed containers copy, objects become references. A `^` inside the remote block cannot unwind frames in the requesting image; the owning service converts the resulting BlockCannotReturn into the call result instead of faulting the peer.

The block's arity is carried in the reference metadata when the block is exported, so arity-dependent decisions such as `cull:` are made locally without a round trip; when the metadata is absent, the proxy asks the owning image once and caches the answer.

```smalltalk
""Owning image: a service publishes a block""
dispatcher register: 'adder' withSessionDo: [ :ignored :session |
	session export: [ :x | x + 1 ] ].

""Client image: the block arrives as a proxy and runs remotely""
addOne := client proxyFor: (client call: 'adder' with: nil timeoutMilliseconds: 3000).
addOne value: 41.    ""=> 42, evaluated in the owning image""
addOne numArgs.      ""=> 1, answered locally from the metadata""
```

The connection selects this proxy when decoding an incoming block reference (see `PRCConnection>>#proxyClassFor:` and `PRCReference>>#metadataFor:`, which records the block's class name and arity at export). See `PRCRemoteObject` for general proxy behavior and `PRCRemoteCollection` for the contrasting case, where blocks passed to a remote collection run locally instead of crossing the wire.
"
Class {
	#name : 'PRCRemoteBlockClosure',
	#superclass : 'PRCRemoteObject',
	#instVars : [
		'numArgs'
	],
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'testing' }
PRCRemoteBlockClosure class >> isBlockClassNamed: aString [
	"The block wire protocol understands the concrete closure classes the VM creates; the abstract name is accepted for robustness."
	^ aString = 'BlockClosure' or: [ aString = 'FullBlockClosure' or: [ aString = 'ClassBlockClosure' ] ]
]

{ #category : 'accessing' }
PRCRemoteBlockClosure class >> proxyProtocolSelectors [
	^ super proxyProtocolSelectors , #(#cull: #cull:ifNone: #isBlock #numArgs #value #value: #value:value: #value:value:value: #valueWithArguments:)
]

{ #category : 'evaluating' }
PRCRemoteBlockClosure >> cull: anObject [
	"Arity is answered locally from metadata, so this decision costs no round trip; only the eventual value: does."
	^ self numArgs = 1
		ifTrue: [ self value: anObject ]
		ifFalse: [ self value ]
]

{ #category : 'evaluating' }
PRCRemoteBlockClosure >> cull: anObject ifNone: noneBlock [
	^ self numArgs = 0
		ifTrue: [ noneBlock value ]
		ifFalse: [ self value: anObject ]
]

{ #category : 'evaluating' }
PRCRemoteBlockClosure >> isBlock [
	^ true
]

{ #category : 'evaluating' }
PRCRemoteBlockClosure >> numArgs [
	"Answer the receiver arity without a round trip when export carried it in metadata; otherwise ask the owning image once and cache."
	numArgs ifNil: [
		numArgs := self prcConnection call: 'Block.numArgs' with: ( Dictionary newFrom: { 
			'receiver' -> self prcReference } ) timeoutMilliseconds: 3000 ].
	^ numArgs
]

{ #category : 'initializing' }
PRCRemoteBlockClosure >> prcInitializeOn: aConnection reference: aReference [
	super prcInitializeOn: aConnection reference: aReference.
	numArgs := aReference metadata at: 'numArgs' ifAbsent: [ nil ].
	^ self
]

{ #category : 'evaluating' }
PRCRemoteBlockClosure >> prcValueWithArguments: anArray [
	"Evaluate the real block in its owning image through the typed block service. Arguments travel like 
	 ordinary invocation arguments: literal-closed containers copy, objects become references. A non-local 
	 return inside the remote block is converted by the service into the call result."
	
	self prcConnection validateRemoteReference: self prcReference.
	
	^ self prcConnection objectFor: ( self prcConnection 
		call: 'Block.invoke' 
		with: ( Dictionary newFrom: { 
			'receiver' -> self prcReference . 
			'arguments' -> ( anArray collect: [ :each | PRCValueTransfer on: each copyContainers: true ] ) } )
		timeoutMilliseconds: 3000 )
]

{ #category : 'evaluating' }
PRCRemoteBlockClosure >> value [
	^ self prcValueWithArguments: #()
]

{ #category : 'evaluating' }
PRCRemoteBlockClosure >> value: anArgument [
	^ self prcValueWithArguments: ( Array with: anArgument )
]

{ #category : 'evaluating' }
PRCRemoteBlockClosure >> value: firstArgument value: secondArgument [
	^ self prcValueWithArguments: ( Array with: firstArgument with: secondArgument )
]

{ #category : 'evaluating' }
PRCRemoteBlockClosure >> value: firstArgument value: secondArgument value: thirdArgument [
	^ self prcValueWithArguments: ( Array with: firstArgument with: secondArgument with: thirdArgument )
]

{ #category : 'evaluating' }
PRCRemoteBlockClosure >> valueWithArguments: anArray [
	^ self prcValueWithArguments: anArray asArray
]
