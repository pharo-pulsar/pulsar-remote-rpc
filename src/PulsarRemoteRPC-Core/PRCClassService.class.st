"
I serve the plain class catalog that local tools need to run completion and styling heuristics against a class owned by another image.

The catalog is deliberately data only: names and selector lists, never behaviours, blocks or parse trees. A client builds a local class facade from it, so everything that traverses or compiles stays in the client image while the class data stays authoritative in the owning image. I sit next to the object, collection and block services.
"
Class {
	#name : 'PRCClassService',
	#superclass : 'Object',
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'as yet unclassified' }
PRCClassService class >> catalog: parameters in: session [
	"Answer plain, copyable class data. The reader already resolved the receiver reference, so this is the real class in its owning image; everything below reads it directly and stays local to this image."
	| target instanceSide |
	target := parameters at: 'receiver'.
	instanceSide := target isMeta ifTrue: [ target instanceSide ] ifFalse: [ target ].
	( target isKindOf: Behavior ) ifFalse: [ self error: 'Remote object is not a class' ].
	^ PRCValueTransfer on: ( Dictionary newFrom: {
		'name' -> target name asString.
		'isMeta' -> ( target isMeta ifTrue: [ 1 ] ifFalse: [ 0 ] ).
		'superclassName' -> ( target superclass ifNil: [ '' ] ifNotNil: [ :superclass | superclass name asString ] ).
		'instVarNames' -> ( target isMeta ifTrue: [ #() ] ifFalse: [ target instVarNames collect: [ :each | each asString ] ] ).
		'classVarNames' -> ( target classVarNames collect: [ :each | each asString ] ).
		'allInstVarNames' -> ( target isMeta ifTrue: [ #() ] ifFalse: [ target allInstVarNames collect: [ :each | each asString ] ] ).
		'sharedPoolNames' -> ( target isMeta ifTrue: [ #() ] ifFalse: [ target sharedPools collect: [ :each | each name asString ] ] ).
		'selectors' -> ( target selectors asArray collect: [ :each | each asString ] ).
		'packageName' -> ( instanceSide package ifNil: [ '' ] ifNotNil: [ :package | package name asString ] ) } )
		copyContainers: true
]

{ #category : 'as yet unclassified' }
PRCClassService class >> installOn: aDispatcher [
	aDispatcher register: 'Class.catalog' withSessionDo: [ :parameters :session | self catalog: parameters in: session ]
]
