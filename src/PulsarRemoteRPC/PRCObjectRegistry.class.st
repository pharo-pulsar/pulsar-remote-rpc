"Strong references owned by one connection. They are cleared on disconnect."
Class {
	#name : #PRCObjectRegistry,
	#superclass : #Object,
	#instVars : [ 'objectsById', 'idsByObject', 'nextId', 'lock' ],
	#category : #'PulsarRemoteRPC-References',
	#package : #PulsarRemoteRPC
}

{ #category : #initialization }
PRCObjectRegistry >> initialize [
	super initialize.
	objectsById := Dictionary new.
	idsByObject := IdentityDictionary new.
	nextId := 0.
	lock := Mutex new
]

{ #category : #accessing }
PRCObjectRegistry >> idFor: anObject [
	^ lock critical: [
		idsByObject at: anObject ifAbsentPut: [
			nextId := nextId + 1.
			objectsById at: nextId put: anObject.
			nextId ] ]
]

{ #category : #accessing }
PRCObjectRegistry >> objectAt: anIdentifier [
	^ lock critical: [
		objectsById at: anIdentifier
			ifAbsent: [ self error: 'Unknown or released RPC reference' ] ]
]

{ #category : #accessing }
PRCObjectRegistry >> size [
	^ lock critical: [ objectsById size ]
]

{ #category : #lifecycle }
PRCObjectRegistry >> releaseId: anIdentifier [
	^ lock critical: [
		| object |
		(objectsById includesKey: anIdentifier)
			ifTrue: [
				object := objectsById removeKey: anIdentifier.
				idsByObject removeKey: object ifAbsent: [ ].
				true ]
			ifFalse: [ false ] ]
]

{ #category : #lifecycle }
PRCObjectRegistry >> clear [
	lock critical: [ objectsById removeAll. idsByObject removeAll ]
]
