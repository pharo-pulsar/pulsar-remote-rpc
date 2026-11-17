"
I am the common superclass of everything that crosses the RPC wire as a first-class value: typed envelopes (PRCWireMessage) and identity descriptors (PRCReference). Codecs dispatch on me once, then call my wire protocol; the policy that interprets those calls stays in the codecs.
"
Class {
	#name : 'PRCWireObject',
	#superclass : 'Object',
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'testing' }
PRCWireObject >> isHello [

	^ false
]
