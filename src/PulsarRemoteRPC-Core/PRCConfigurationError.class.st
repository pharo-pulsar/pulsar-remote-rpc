"
An RPC server, session or registry was configured with an invalid or forbidden value (limits, intervals, lease durations, page sizes, endpoint policy) or configured after it started.
"
Class {
	#name : 'PRCConfigurationError',
	#superclass : 'PRCError',
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'descriptions' }
PRCConfigurationError class >> description [

	^ 'The RPC configuration is invalid.'
]
