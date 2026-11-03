"An opt-in snapshot of selectors defined directly on one class and side."
Class {
	#name : #PRCMethodCatalogService,
	#superclass : #Object,
	#instVars : [ 'selectorsBlock' ],
	#category : #'PulsarRemoteRPC-Catalog',
	#package : #PulsarRemoteRPC
}

{ #category : #registration }
PRCMethodCatalogService class >> installOn: aDispatcher [
	^ self new installOn: aDispatcher
]

{ #category : #initialization }
PRCMethodCatalogService >> initialize [
	super initialize.
	selectorsBlock := [ :aClass :side |
		(side = 'instance' ifTrue: [ aClass ] ifFalse: [ aClass class ]) selectors ]
]

{ #category : #accessing }
PRCMethodCatalogService >> selectorsBlock: aBlock [
	selectorsBlock := aBlock
]

{ #category : #registration }
PRCMethodCatalogService >> installOn: aDispatcher [
	aDispatcher register: 'Methods.open' withSessionDo: [ :parameters :session |
		self open: parameters in: session ].
	^ self
]

{ #category : #operations }
PRCMethodCatalogService >> open: parameters in: session [
	| aClass side names |
	(parameters isKindOf: Dictionary)
		ifFalse: [ self error: 'Invalid method catalog parameters' ].
	aClass := parameters at: 'class' ifAbsent: [ nil ].
	side := parameters at: 'side' ifAbsent: [ nil ].
	((aClass isKindOf: Class) and: [ side = 'instance' or: [ side = 'class' ] ])
		ifFalse: [ self error: 'Expected a class reference and instance or class side' ].
	names := ((selectorsBlock value: aClass value: side)
		collect: [ :selector | selector asString ]) asSortedCollection asArray.
	^ session export: names
]
