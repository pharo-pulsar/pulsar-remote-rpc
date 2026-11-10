"
I am the local proxy for a block that lives in the peer image. My value: protocol evaluates the real block in its home image through the Block.invoke service, never by forwarding a generic send. A non-local return inside the remote block cannot reach its unwound home frame; the service converts BlockCannotReturn and answers the unwinding value as the call result. numArgs is carried in the reference metadata at export so cull: and arity checks run here without a round trip.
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
	"Evaluate the real block in its owning image through the typed block service. Arguments travel like ordinary invocation arguments: literal-closed containers copy, objects become references. A non-local return inside the remote block is converted by the service into the call result."
	self prcConnection validateRemoteReference: self prcReference.
	^ self prcConnection objectFor: ( self prcConnection call: 'Block.invoke' with: ( Dictionary newFrom: {
		'receiver' -> self prcReference . 'arguments' -> ( anArray collect: [ :each | PRCValueTransfer on: each copyContainers: true ] ) } )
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
