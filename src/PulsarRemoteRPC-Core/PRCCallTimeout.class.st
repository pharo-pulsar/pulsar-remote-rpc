"
A pending RPC call did not get its answer within the allotted time.
"
Class {
	#name : 'PRCCallTimeout',
	#superclass : 'PRCError',
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'descriptions' }
PRCCallTimeout class >> description [

	^ 'The RPC call timed out.'
]
