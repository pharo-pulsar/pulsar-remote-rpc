"
Optional target-side class and package catalog. Each open call snapshots and sorts names in one exported array; pages copy name strings, avoiding a remote class handle per entry. Ordinary object sends through remote environment can also access classes.

Target image:
    PRCClassCatalogService installOn: server dispatcher.

Client image:
    names := remote collectionFor: (remote call: 'Classes.open' with: nil timeoutMilliseconds: 3000).
    names pageFrom: 1 count: 128.

Classes.resolve returns a descriptor for an actual target class. Details, comment and direct subclasses are read on demand. A snapshot freezes names at opening but later lookups see current class state.
"
Class {
	#name : 'PRCClassCatalogService',
	#superclass : 'Object',
	#instVars : [
		'classesBlock'
	],
	#category : 'PulsarRemoteRPC-Server',
	#package : 'PulsarRemoteRPC-Server'
}

{ #category : 'registration' }
PRCClassCatalogService class >> installOn: aDispatcher [
	"Install optional Classes.* and Packages.open handlers in the target image, using one service instance. Ordinary proxy access to Smalltalk globals does not require this catalog."
	^ self new installOn: aDispatcher
]

{ #category : 'accessing' }
PRCClassCatalogService >> classesBlock: aBlock [
	classesBlock := aBlock
]

{ #category : 'operations' }
PRCClassCatalogService >> commentFor: aClass [
	| comment |
	(aClass isKindOf: Class)
		ifFalse: [ PRCInvalidTargetError signal: 'Expected a class reference' ].
	comment := aClass comment.
	^ comment ifNotNil: [ comment asString ]
]

{ #category : 'operations' }
PRCClassCatalogService >> detailsFor: aClass [
	(aClass isKindOf: Class)
		ifFalse: [ PRCInvalidTargetError signal: 'Expected a class reference' ].
	^ Dictionary newFrom: {
		'name' -> aClass name asString.
		'superclass' -> (aClass superclass ifNotNil: [ :parent | parent name asString ]).
		'package' -> aClass packageName asString.
		'instanceVariables' -> (aClass instVarNames collect: [ :name | name asString ]).
		'classInstanceVariables' -> (aClass class instVarNames collect: [ :name | name asString ]).
		'classVariables' -> (aClass classVarNames collect: [ :name | name asString ]) }
]

{ #category : 'initialization' }
PRCClassCatalogService >> initialize [
	super initialize.
	classesBlock := [ Smalltalk allClasses ]
]

{ #category : 'registration' }
PRCClassCatalogService >> installOn: aDispatcher [
	aDispatcher
		register: 'Packages.open' withSessionDo: [ :ignored :session | self packagesIn: session ];
		register: 'Classes.open' withSessionDo: [ :parameters :session | self open: parameters in: session ];
		register: 'Classes.resolve' withSessionDo: [ :name :session | self resolve: name in: session ];
		register: 'Classes.subclasses' withSessionDo: [ :aClass :session | self subclassesOf: aClass in: session ];
		register: 'Classes.comment' withSessionDo: [ :aClass :session | self commentFor: aClass ];
		register: 'Classes.details' withSessionDo: [ :aClass :session | self detailsFor: aClass ].
	^ self
]

{ #category : 'operations' }
PRCClassCatalogService >> open: parameters in: session [
	"Snapshot sorted class names, optionally filtered by a package string, and export one array handle. Paging that handle copies names without exporting every class."
	| names package classes |
	parameters ifNotNil: [
		(parameters isKindOf: Dictionary)
			ifFalse: [ PRCInvalidParametersError signal: 'Expected class catalog parameters' ] ].
	package := parameters ifNil: [ nil ] ifNotNil: [ parameters at: 'package' ifAbsent: [ nil ] ].
	(package isNil or: [ package isString and: [ package isEmpty not ] ])
		ifFalse: [ PRCInvalidParametersError signal: 'Expected a package name string' ].
	classes := classesBlock value.
	package ifNotNil: [
		classes := classes select: [ :aClass | aClass packageName asString = package ] ].
	names := ((classes collect: [ :aClass | aClass name asString ])
		asSortedCollection) asArray.
	^ session export: names
]

{ #category : 'operations' }
PRCClassCatalogService >> openIn: session [
	^ self open: nil in: session
]

{ #category : 'operations' }
PRCClassCatalogService >> packagesIn: session [
	| names |
	names := (((classesBlock value collect: [ :aClass | aClass packageName asString ])
		asSet asSortedCollection) asArray).
	^ session export: names
]

{ #category : 'operations' }
PRCClassCatalogService >> resolve: name in: session [
	"Look up a current class by exact name and export the actual class, not a name snapshot. The client can turn its returned descriptor into a proxy using remote proxyFor:."
	| aClass |
	(name isString and: [ name isEmpty not ])
		ifFalse: [ PRCInvalidParametersError signal: 'Expected a class name string' ].
	aClass := classesBlock value
		detect: [ :each | each name asString = name ]
		ifNone: [ PRCInvalidTargetError signal: 'Unknown class: ', name ].
	^ session export: aClass
]

{ #category : 'operations' }
PRCClassCatalogService >> subclassesOf: aClass in: session [
	| names |
	(aClass isKindOf: Class)
		ifFalse: [ PRCInvalidTargetError signal: 'Expected a class reference' ].
	names := (((classesBlock value select: [ :each | each superclass == aClass ])
		collect: [ :each | each name asString ]) asSortedCollection) asArray.
	^ session export: names
]
