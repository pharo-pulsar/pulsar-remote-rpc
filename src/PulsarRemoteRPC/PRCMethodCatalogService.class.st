"Opt-in selector snapshots and source reads for methods defined directly on a class."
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
	aDispatcher
		register: 'Methods.open' withSessionDo: [ :parameters :session |
			self open: parameters in: session ];
		register: 'Methods.source' withSessionDo: [ :parameters :session |
			self source: parameters in: session ].
	^ self
]

{ #category : #validation }
PRCMethodCatalogService >> targetFor: parameters [
	| aClass side |
	(parameters isKindOf: Dictionary)
		ifFalse: [ self error: 'Invalid method catalog parameters' ].
	aClass := parameters at: 'class' ifAbsent: [ nil ].
	side := parameters at: 'side' ifAbsent: [ nil ].
	((aClass isKindOf: Class) and: [ side = 'instance' or: [ side = 'class' ] ])
		ifFalse: [ self error: 'Expected a class reference and instance or class side' ].
	^ side = 'instance' ifTrue: [ aClass ] ifFalse: [ aClass class ]
]

{ #category : #operations }
PRCMethodCatalogService >> open: parameters in: session [
	| aClass side names |
	self targetFor: parameters.
	aClass := parameters at: 'class'.
	side := parameters at: 'side'.
	names := ((selectorsBlock value: aClass value: side)
		collect: [ :selector | selector asString ]) asSortedCollection asArray.
	^ session export: names
]

{ #category : #operations }
PRCMethodCatalogService >> source: parameters in: session [
	| target name selector |
	target := self targetFor: parameters.
	name := parameters at: 'selector' ifAbsent: [ nil ].
	(name isString and: [ name isEmpty not ])
		ifFalse: [ self error: 'Expected a selector string' ].
	selector := target selectors
		detect: [ :each | each asString = name ]
		ifNone: [ self error: 'Method is not defined on this side: ', name ].
	^ (target compiledMethodAt: selector) sourceCode
]
