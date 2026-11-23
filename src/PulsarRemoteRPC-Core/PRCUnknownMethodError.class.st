"
No handler is registered for the requested RPC method, or the requested method is not defined on the targeted class side.
"
Class {
	#name : 'PRCUnknownMethodError',
	#superclass : 'PRCError',
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'descriptions' }
PRCUnknownMethodError class >> description [

	^ 'The requested RPC method is unknown.'
]
