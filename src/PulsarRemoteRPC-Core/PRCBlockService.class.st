"
The owning-image end of the block proxy protocol, local counterpart of `PRCRemoteBlockClosure`. When the peer invokes a proxy for a closure that this image owns, the request reaches this service and the real block is evaluated here — the only place its home frame exists. Arguments arrive as ordinary RPC values and the answer leaves as one, so the closure runs with normal semantics while never crossing the wire itself.

The wire protocol is deliberately typed rather than a generic send: the peer can invoke the block and ask its arity, but can send it no other messages. If a served block attempts a non-local return after its home frame has unwound, the resulting BlockCannotReturn is converted into the unwinding value as the call result instead of faulting the peer. Arity queries let the proxy side settle arity-dependent decisions without an evaluation round trip.

The service installs automatically on every connection. The receiving block is resolved and pi
nned by the reader before the handler runs, so the closure stays alive for the duration of its evaluation.

```smalltalk
""Owning image: a service exports a block""
dispatcher register: 'adder' withSessionDo: [ :ignored :session |
	session export: [ :x | x + 1 ] ].

""Peer image: invoking the proxy reaches this service""
addOne := client proxyFor: (client call: 'adder' with: nil timeoutMilliseconds: 3000).
addOne value: 41.   ""=> 42; Block.invoke evaluates the block in the owning image""
```

See `PRCRemoteBlockClosure` for the proxy side that calls this service, and PRCRemoteCollection for the opposite policy, where blocks stay in the requesting image and data is what travels.
"
Class {
	#name : 'PRCBlockService',
	#superclass : 'Object',
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'as yet unclassified' }
PRCBlockService class >> installOn: aDispatcher [
	aDispatcher register: 'Block.invoke' withSessionDo: [ :parameters :session | self invokeBlock: parameters in: session ].
	aDispatcher register: 'Block.numArgs' withSessionDo: [ :parameters :session | self numArgs: parameters in: session ]
]

{ #category : 'as yet unclassified' }
PRCBlockService class >> invokeBlock: parameters in: session [
	"The reader already resolved the receiver descriptor to the real local block and pinned it. Evaluate with ordinary argument semantics. A BlockCannotReturn means the block attempted its non-local return after its home frame unwound: the unwinding value becomes the call result instead of faulting the peer."
	| block arguments result |
	block := parameters at: 'receiver'.
	( block isKindOf: BlockClosure )
		ifFalse: [ PRCInvalidTargetError signal: 'Remote object is not a block' ].
	arguments := parameters at: 'arguments' ifAbsent: [ #() ].
	( arguments isKindOf: Array )
		ifFalse: [ PRCInvalidParametersError signal: 'Block arguments must be an array' ].
	arguments := arguments collect: [ :each | session objectFor: each ].
	result := [ block valueWithArguments: arguments ]
		on: BlockCannotReturn
		do: [ :error | error instVarNamed: #result ].
	^ self resultFor: result in: session
]

{ #category : 'as yet unclassified' }
PRCBlockService class >> numArgs: parameters in: session [
	| block |
	block := parameters at: 'receiver'.
	( block isKindOf: BlockClosure )
		ifFalse: [ PRCInvalidTargetError signal: 'Remote object is not a block' ].
	^ self resultFor: block numArgs in: session
]

{ #category : 'as yet unclassified' }
PRCBlockService class >> resultFor: result in: session [
	^ PRCValueTransfer on: result
]
