"
A wire frame violates the framing rules (size beyond the negotiated frame limit).
"
Class {
	#name : 'PRCFrameError',
	#superclass : 'PRCProtocolError',
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'descriptions' }
PRCFrameError class >> description [

	^ 'The wire frame violates the framing limits.'
]
