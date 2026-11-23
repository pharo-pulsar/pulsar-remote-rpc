"
A wire message map is invalid: missing or unknown message type, malformed method name, scheduling, hold, debug or cancellation fields, or a rejected handshake.
"
Class {
	#name : 'PRCMessageError',
	#superclass : 'PRCProtocolError',
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'descriptions' }
PRCMessageError class >> description [

	^ 'The RPC message is invalid.'
]
