"
I represent the expected cancellation of a debuggable RPC request when its remote debug session is terminated. PRCConnection creates me only for an unlocated DebugTerminated completion of a debuggable pending call. I preserve failure semantics while allowing Pulsar's central lifecycle-error handling to avoid opening a replacement debugger. I do not imply that the connection has closed.
"
Class {
	#name : 'PRCRemoteDebugTerminated',
	#superclass : 'PRCRemoteError',
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'testing' }
PRCRemoteDebugTerminated >> isExpectedDisconnection [

	^ true
]
