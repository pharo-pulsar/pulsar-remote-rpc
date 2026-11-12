"
I mirror a peer package just enough for completion heuristics to scope global names locally.

The class that owns the completed code lives in the client image, so enumerating the peer package tree would cost one round trip per class and suggest names compiled against the wrong globals. This mirror answers local package data instead: the local package with the same name when it exists, otherwise an empty class list.
"
Class {
	#name : 'PRCRemotePackage',
	#superclass : 'Object',
	#instVars : [
		'name'
	],
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'instance creation' }
PRCRemotePackage class >> named: aString [ ^ self new name: aString; yourself
]

{ #category : 'accessing' }
PRCRemotePackage >> definedClasses [
	| localPackage |
	name isEmpty ifTrue: [ ^ #() ].
	localPackage := PackageOrganizer default packageNamed: name asSymbol ifAbsent: [ nil ].
	^ localPackage ifNil: [ #() ] ifNotNil: [ :package | package definedClasses ]
]

{ #category : 'accessing' }
PRCRemotePackage >> definedMethodsForClass: aClass [ ^ #()
]

{ #category : 'accessing' }
PRCRemotePackage >> extensionSelectors [ ^ #()
]

{ #category : 'accessing' }
PRCRemotePackage >> name [ ^ name
]

{ #category : 'accessing' }
PRCRemotePackage >> name: aString [ name := aString
]

{ #category : 'accessing' }
PRCRemotePackage >> organizer [ ^ PackageOrganizer default
]

{ #category : 'printing' }
PRCRemotePackage >> printOn: aStream [ aStream nextPutAll: 'package '; nextPutAll: name asString
]

{ #category : 'accessing' }
PRCRemotePackage >> visibleSelectorForSymbol: aSymbol [ ^ aSymbol
]
