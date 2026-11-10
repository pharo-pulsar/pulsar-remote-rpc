"
I serve block evaluation requests for blocks owned by this image. My wire protocol is typed (Block.invoke, Block.numArgs) so closure invocation never travels as a generic Object.invoke send. A non-local return inside a served block cannot reach an unwound home frame; I convert BlockCannotReturn and answer the unwinding value as the call result.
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
		ifFalse: [ self error: 'Remote object is not a block' ].
	arguments := parameters at: 'arguments' ifAbsent: [ #() ].
	( arguments isKindOf: Array )
		ifFalse: [ self error: 'Block arguments must be an array' ].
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
		ifFalse: [ self error: 'Remote object is not a block' ].
	^ self resultFor: block numArgs in: session
]

{ #category : 'as yet unclassified' }
PRCBlockService class >> resultFor: result in: session [
	^ PRCValueTransfer on: result
]
