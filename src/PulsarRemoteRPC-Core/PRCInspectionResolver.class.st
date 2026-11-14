"
I decide which class in this image drives the inspection of a remote object. A proxy names a class that may not exist here, so I read the class name recorded in the reference metadata and use it when it exists; otherwise I ask the owning image for its superclass names and take the closest local ancestor, falling back to Object. The resolved class supplies the inspection pragmas, slot layout and rendering methods, while the values keep coming from the image that owns the object. Used by the PRCRemoteObject inspection protocol.
"
Class {
	#name : 'PRCInspectionResolver',
	#superclass : 'Object',
	#instVars : [
		'remoteObject',
		'remoteClassName',
		'resolvedClass'
	],
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'resolving' }
PRCInspectionResolver class >> classNamedOrNil: aString [
	"Answer the local instance-side class named aString, or nil when there is no such class."

	| baseName behavior |
	aString ifNil: [ ^ nil ].
	baseName := aString copyReplaceAll: ' class' with: ''.
	baseName isEmpty ifTrue: [ ^ nil ].
	behavior := Smalltalk globals at: baseName asSymbol ifAbsent: [ ^ nil ].
	^ (behavior isKindOf: ClassDescription)
		  ifTrue: [ behavior instanceSide ]
		  ifFalse: [ nil ]
]

{ #category : 'resolving' }
PRCInspectionResolver class >> firstLocalClassFromNames: aCollectionOfNames [
	"Answer the first class in the name chain that exists in this image."

	^ aCollectionOfNames inject: nil into: [ :found :eachName | found ifNil: [ self classNamedOrNil: eachName ] ]
]

{ #category : 'instance creation' }
PRCInspectionResolver class >> on: aRemoteObject [

	^ self new
		  remoteObject: aRemoteObject;
		  yourself
]

{ #category : 'resolving' }
PRCInspectionResolver >> localMirrorClass [
	"Class exports record the class name itself, so the local mirror of a class object is its metaclass; other exports record the object's class name."
	| kind local |
	kind := self remoteObject prcRemoteKind.
	kind = 'metaclass' ifTrue: [ ^ Metaclass ].
	local := self class classNamedOrNil: self remoteClassName.
	local ifNil: [ local := self class firstLocalClassFromNames: self remoteSuperclassListNames ].
	local ifNil: [ ^ nil ].
	^ kind = 'class'
		ifTrue: [ local class ]
		ifFalse: [ local ]
]

{ #category : 'accessing' }
PRCInspectionResolver >> remoteClassName [

	^ remoteClassName
]

{ #category : 'accessing' }
PRCInspectionResolver >> remoteObject [

	^ remoteObject
]

{ #category : 'initializing' }
PRCInspectionResolver >> remoteObject: aRemoteObject [

	remoteObject := aRemoteObject.
	remoteClassName := aRemoteObject prcRemoteClassName
]

{ #category : 'private' }
PRCInspectionResolver >> remoteSuperclassListNames [
	"Ask the remote image for the superclass names, one message per level."

	| current names |
	names := OrderedCollection new.
	current := self remoteObject class superclass.
	[ current isNil ] whileFalse: [
			names add: current name asString.
			current := current superclass ].
	^ names
]

{ #category : 'resolving' }
PRCInspectionResolver >> resolvedClass [
	"Answer the local class whose inspection pragmas render the remote object."
	resolvedClass ifNotNil: [ ^ resolvedClass ].
	resolvedClass := self localMirrorClass.
	resolvedClass ifNil: [ resolvedClass := Object ].
	^ resolvedClass
]
