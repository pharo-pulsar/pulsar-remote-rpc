"
A wire payload cannot be encoded or decoded by the active codec (truncated or trailing data, invalid lengths, nesting beyond the depth limit, unsupported or non-string values).
"
Class {
	#name : 'PRCWireValueError',
	#superclass : 'PRCProtocolError',
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'descriptions' }
PRCWireValueError class >> description [

	^ 'The wire payload cannot be encoded or decoded.'
]
