"
A local mirror of the binding names of a remote environment.

Built from the chunk strings served by Environment.bindings: names are sorted once, then prefix questions are answered with a binary search and never travel. Instances are cached per connection and refreshed by TTL or explicit invalidation.
"
Class {
	#name : 'PRCEnvironmentBindings',
	#superclass : 'Object',
	#instVars : [
		'names',
		'fetchedAt'
	],
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'instance creation' }
PRCEnvironmentBindings class >> fromChunks: aCollection [
	| names |
	names := OrderedCollection new.
	aCollection do: [ :chunk |
		( chunk isKindOf: String ) ifTrue: [
			chunk lines do: [ :each |
				each isEmpty ifFalse: [ names add: each ] ] ] ].
	^ self new names: names asSortedCollection asArray; yourself
]

{ #category : 'accessing' }
PRCEnvironmentBindings >> fetchedAt [
	^ fetchedAt
]

{ #category : 'testing' }
PRCEnvironmentBindings >> hasBindingBeginningWith: aString [
	| searchBlock |
	searchBlock := [ :element |
		( element beginsWith: aString )
			ifTrue: [ 0 ]
			ifFalse: [ aString < element ifTrue: [ -1 ] ifFalse: [ 1 ] ] ].
	^ ( names findBinary: searchBlock ifNone: [ nil ] ) notNil
]

{ #category : 'testing' }
PRCEnvironmentBindings >> isExpiredFor: milliseconds [
	fetchedAt ifNil: [ ^ true ].
	^ ( Time millisecondClockValue - fetchedAt ) > milliseconds
]

{ #category : 'accessing' }
PRCEnvironmentBindings >> names [
	^ names
]

{ #category : 'accessing' }
PRCEnvironmentBindings >> names: aCollection [
	names := aCollection
]
