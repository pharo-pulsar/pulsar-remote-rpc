"
An object reference is malformed or belongs to a foreign endpoint or session (bad fields, unknown owner, wrong session or peer).
"
Class {
	#name : 'PRCReferenceInvalid',
	#superclass : 'PRCReferenceError',
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'descriptions' }
PRCReferenceInvalid class >> description [

	^ 'The RPC object reference is malformed or foreign.'
]
