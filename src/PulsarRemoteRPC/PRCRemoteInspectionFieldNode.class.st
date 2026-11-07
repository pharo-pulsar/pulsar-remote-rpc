"
An inspection field of a remote object: its slot comes from the locally resolved class, its value is read from the image that owns the object, and in-place editing is refused because write-back is not defined. When a value is itself remote, expanding the node keeps building fields locally through the resolved hierarchy; local values use the standard nodes. Used by PRCRemoteRawInspectionPresenter.
"
Class {
	#name : 'PRCRemoteInspectionFieldNode',
	#superclass : 'StInspectorSlotNode',
	#category : 'PulsarRemoteRPC-Inspection',
	#package : 'PulsarRemoteRPC',
	#tag : 'Inspection'
}

{ #category : 'instance creation' }
PRCRemoteInspectionFieldNode class >> slot: aSlot hostObject: anObject [

	^ self new
		  slot: aSlot;
		  hostObject: anObject;
		  yourself
]

{ #category : 'overridden' }
PRCRemoteInspectionFieldNode >> canSave [

	^ false
]

{ #category : 'overridden' }
PRCRemoteInspectionFieldNode >> children [
	"Expand remote values through the resolved hierarchy and local values through the standard nodes."

	| value |
	value := self value.
	(value isKindOf: PRCRemoteObject) ifTrue: [ ^ PRCRemoteRawInspectionPresenter fieldNodesForRemote: value ].
	^ super children
]

{ #category : 'overridden' }
PRCRemoteInspectionFieldNode >> rawValue [

	^ self hostObject instVarNamed: self slot name
]
