"
I render the Raw tab of a remote object. The field names come from the slot layout of the locally resolved class and each value is fetched from the image that owns the object, one message per field. See PRCInspectionResolver for class resolution and PRCRemoteInspectionFieldNode for the fields I build.
"
Class {
	#name : 'PRCRemoteRawInspectionPresenter',
	#superclass : 'StRawInspectionPresenter',
	#category : 'PulsarRemoteRPC-Inspection',
	#package : 'PulsarRemoteRPC',
	#tag : 'Inspection'
}

{ #category : 'instance side node building' }
PRCRemoteRawInspectionPresenter class >> fieldNodesForRemote: aRemoteObject [
	"Answer one field node per slot of the locally resolved class."

	^ (aRemoteObject prcInspectionClass allSlots collect: [ :eachSlot |
		   PRCRemoteInspectionFieldNode slot: eachSlot hostObject: aRemoteObject ]) asArray
]

{ #category : 'overridden' }
PRCRemoteRawInspectionPresenter >> modelInspectorNodes [

	^ self class fieldNodesForRemote: self model
]
