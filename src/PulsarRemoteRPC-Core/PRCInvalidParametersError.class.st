"
The parameters of an RPC request do not have the shape the service requires (missing, wrongly typed or out-of-range fields).
"
Class {
	#name : 'PRCInvalidParametersError',
	#superclass : 'PRCError',
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'descriptions' }
PRCInvalidParametersError class >> description [

	^ 'The RPC request parameters are invalid.'
]
