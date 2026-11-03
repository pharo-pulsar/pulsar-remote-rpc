"An opt-in catalog of ordinary classes. Each open call exports a fixed name snapshot."
Class {
	#name : #PRCClassCatalogService,
	#superclass : #Object,
	#instVars : [ 'classesBlock' ],
	#category : #'PulsarRemoteRPC-Catalog',
	#package : #PulsarRemoteRPC
}

{ #category : #registration }
PRCClassCatalogService class >> installOn: aDispatcher [
	^ self new installOn: aDispatcher
]

{ #category : #initialization }
PRCClassCatalogService >> initialize [
	super initialize.
	classesBlock := [ Smalltalk allClasses ]
]

{ #category : #accessing }
PRCClassCatalogService >> classesBlock: aBlock [
	classesBlock := aBlock
]

{ #category : #registration }
PRCClassCatalogService >> installOn: aDispatcher [
	aDispatcher
		register: 'Classes.open' withSessionDo: [ :ignored :session | self openIn: session ];
		register: 'Classes.resolve' withSessionDo: [ :name :session | self resolve: name in: session ];
		register: 'Classes.details' withSessionDo: [ :aClass :session | self detailsFor: aClass ].
	^ self
]

{ #category : #operations }
PRCClassCatalogService >> openIn: session [
	| names |
	names := ((classesBlock value collect: [ :aClass | aClass name asString ])
		asSortedCollection) asArray.
	^ session export: names
]

{ #category : #operations }
PRCClassCatalogService >> resolve: name in: session [
	| aClass |
	(name isString and: [ name isEmpty not ])
		ifFalse: [ self error: 'Expected a class name string' ].
	aClass := classesBlock value
		detect: [ :each | each name asString = name ]
		ifNone: [ self error: 'Unknown class: ', name ].
	^ session export: aClass
]

{ #category : #operations }
PRCClassCatalogService >> detailsFor: aClass [
	(aClass isKindOf: Class)
		ifFalse: [ self error: 'Expected a class reference' ].
	^ Dictionary newFrom: {
		'name' -> aClass name asString.
		'superclass' -> (aClass superclass ifNotNil: [ :parent | parent name asString ]).
		'package' -> aClass packageName asString.
		'instanceVariables' -> (aClass instVarNames collect: [ :name | name asString ]).
		'classInstanceVariables' -> (aClass class instVarNames collect: [ :name | name asString ]).
		'classVariables' -> (aClass classVarNames collect: [ :name | name asString ]) }
]
