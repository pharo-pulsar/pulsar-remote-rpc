"
Internal marker for one application argument or result at the boundary of Object.invoke. Structural request maps and argument arrays remain encoded as containers; each marked application value is copied if it meets the small-value policy or exported as one object. The marker defers any automatic export until PRCConnection is encoding a frame, so failed encoding can roll back new publications. copyContainers records the transfer direction: an argument transfer may also copy a literal-closed container, while a result stays one reference so remote collections keep their paging views and identity.
"
Class {
	#name : 'PRCValueTransfer',
	#superclass : 'Object',
	#instVars : [
		'value',
		'copyContainers'
	],
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'private' }
PRCValueTransfer class >> on: anObject [
^ self new value: anObject; yourself
]

{ #category : 'private' }
PRCValueTransfer class >> on: anObject copyContainers: aBoolean [
^ self new value: anObject; copyContainers: aBoolean; yourself
]

{ #category : 'private' }
PRCValueTransfer >> copyContainers [
	"Answer whether this transfer may copy literal-closed containers instead of
	exporting them. Only argument transfers set this; results keep traveling as
	references so paging views and remote identity survive."
^ copyContainers == true
]

{ #category : 'private' }
PRCValueTransfer >> copyContainers: aBoolean [
copyContainers := aBoolean
]

{ #category : 'private' }
PRCValueTransfer >> value [
^ value
]

{ #category : 'private' }
PRCValueTransfer >> value: anObject [
value := anObject
]
