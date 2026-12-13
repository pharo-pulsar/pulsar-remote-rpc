"
An object reference (or failure locator) was released, expired or never existed, so it can no longer be used or renewed.
"
Class {
	#name : 'PRCReferenceExpired',
	#superclass : 'PRCReferenceError',
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'descriptions' }
PRCReferenceExpired class >> description [

	^ 'The RPC reference has been released or has expired.'
]

{ #category : 'testing' }
PRCReferenceExpired >> isExpectedDisconnection [

	^ true
]
