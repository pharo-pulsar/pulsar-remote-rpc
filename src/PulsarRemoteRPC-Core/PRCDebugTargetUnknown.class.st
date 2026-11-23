"
The debug stop, debug frame or remote temporary named by a debug request is unknown, stale, or does not belong to this session.
"
Class {
	#name : 'PRCDebugTargetUnknown',
	#superclass : 'PRCDebugError',
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'descriptions' }
PRCDebugTargetUnknown class >> description [

	^ 'The debug stop or debug frame is unknown or stale.'
]
