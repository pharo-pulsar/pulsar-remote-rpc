"
Abstract root of all RPC faults raised locally by this library (connection lifecycle, wire protocol, references, parameters, debug sessions). Rescue PRCError to catch any RPC fault. Remote failures coming from a peer are PRCRemoteError, not instances of this family.
"
Class {
	#name : 'PRCError',
	#superclass : 'Error',
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}
