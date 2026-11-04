"Marks one application object at an argument or result boundary; envelopes remain structural values."
Class {
	#name : #PRCValueTransfer,
	#superclass : #Object,
	#instVars : [ 'value' ],
	#category : #'PulsarRemoteRPC-References',
	#package : #PulsarRemoteRPC
}

{ #category : #'private' }
PRCValueTransfer class >> on: anObject [
^ self new value: anObject; yourself
]

{ #category : #'private' }
PRCValueTransfer >> value: anObject [
value := anObject
]

{ #category : #'private' }
PRCValueTransfer >> value [
^ value
]
