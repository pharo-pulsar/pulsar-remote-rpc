"
An RPC operation was attempted on a connection or session that is no longer running. Raised by client and server connection guards.
"
Class {
	#name : 'PRCConnectionClosed',
	#superclass : 'PRCError',
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'descriptions' }
PRCConnectionClosed class >> description [

	^ 'The RPC connection is closed.'
]

{ #category : 'testing' }
PRCConnectionClosed >> isExpectedDisconnection [

	^ true
]
