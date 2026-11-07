"
Internal marker for one application argument or result at the boundary of Object.invoke. Structural request maps and argument arrays remain encoded as containers; each marked application value is copied if it meets the small-value policy or exported as one object. The marker defers any automatic export until PRCConnection is encoding a frame, so failed encoding can roll back new publications.
"
Class {
	#name : 'PRCValueTransfer',
	#superclass : 'Object',
	#instVars : [
		'value'
	],
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'private' }
PRCValueTransfer class >> on: anObject [
^ self new value: anObject; yourself
]

{ #category : 'private' }
PRCValueTransfer >> value [
^ value
]

{ #category : 'private' }
PRCValueTransfer >> value: anObject [
value := anObject
]
