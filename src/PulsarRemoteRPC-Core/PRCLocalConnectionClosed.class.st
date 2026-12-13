"
A locally generated failure of a pending RPC call when its connection closes. It preserves the PRCRemoteError protocol while distinguishing expected transport teardown from genuine peer failures.
"
Class {
	#name : 'PRCLocalConnectionClosed',
	#superclass : 'PRCRemoteError',
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'testing' }
PRCLocalConnectionClosed >> isExpectedDisconnection [

	^ true
]
