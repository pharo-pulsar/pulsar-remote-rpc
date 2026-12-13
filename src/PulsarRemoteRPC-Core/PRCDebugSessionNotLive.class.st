"
A remote debug session is no longer live: it finished, was terminated, or its connection closed.
"
Class {
	#name : 'PRCDebugSessionNotLive',
	#superclass : 'PRCDebugError',
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'descriptions' }
PRCDebugSessionNotLive class >> description [

	^ 'The remote debug session is no longer live.'
]

{ #category : 'testing' }
PRCDebugSessionNotLive >> isExpectedDisconnection [

	^ true
]
