"
A fault in the remote debug protocol that is not covered by a more specific subclass, e.g. an unknown debug session handle or a debug stop owned by another session. Subclasses: PRCDebugSessionNotLive, PRCDebugTargetUnknown.
"
Class {
	#name : 'PRCDebugError',
	#superclass : 'PRCError',
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'descriptions' }
PRCDebugError class >> description [

	^ 'The remote debug protocol request failed.'
]
