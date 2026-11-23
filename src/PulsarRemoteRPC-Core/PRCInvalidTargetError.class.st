"
The target of an RPC operation is the wrong kind of object for that operation (not a block/class/dictionary, not a TestCase subclass, an unknown test class or selector, a local method against a remote receiver).
"
Class {
	#name : 'PRCInvalidTargetError',
	#superclass : 'PRCError',
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'descriptions' }
PRCInvalidTargetError class >> description [

	^ 'The target of the RPC operation is of the wrong kind.'
]
