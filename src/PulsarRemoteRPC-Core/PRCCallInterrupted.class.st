"
Waiting for a pending RPC call was interrupted (thread killed or process interrupted).
"
Class {
	#name : 'PRCCallInterrupted',
	#superclass : 'PRCError',
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'descriptions' }
PRCCallInterrupted class >> description [

	^ 'Waiting for the RPC call was interrupted.'
]
