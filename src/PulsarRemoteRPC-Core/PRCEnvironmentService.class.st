"
Serve the binding names of the environment that owns a class in this image.

Completion and parsing ask a class whether it has a binding starting with a prefix. The class level data (instance variables, class variables, shared pools) travels with the class catalog; the environment level names (class names, non-class globals, pseudo variables) are shared by every class in that environment and change less often, so they travel once per connection as a few chunk strings. Chunking respects the copy byte budget.
"
Class {
	#name : 'PRCEnvironmentService',
	#superclass : 'Object',
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'as yet unclassified' }
PRCEnvironmentService class >> bindings: parameters in: session [
	"Answer the environment binding names as a few chunk strings (LF separated)."
	| target environment names |
	target := parameters at: 'receiver'.
	( target isKindOf: Behavior ) ifFalse: [ PRCInvalidTargetError signal: 'Remote object is not a class' ].
	environment := target environment.
	names := ( ( environment classNames collect: [ :each | each asString ] )
		, ( environment nonClassNames collect: [ :each | each asString ] )
		, ( environment pseudoVariables keys collect: [ :each | each asString ] ) ) asSet asArray.
	names := names asSortedCollection asArray.
	^ PRCValueTransfer on: ( self chunksOf: names ) copyContainers: true
]

{ #category : 'as yet unclassified' }
PRCEnvironmentService class >> chunksOf: aCollection [
	"Split sorted names into chunks that stay below the copy byte budget; each chunk is one copied string."
	| maxBytes chunks chunk size |
	maxBytes := 200000.
	chunks := OrderedCollection new.
	chunk := WriteStream on: String new.
	size := 0.
	aCollection do: [ :name | | nameSize |
		nameSize := name utf8Encoded size + 1.
		( size + nameSize > maxBytes and: [ size > 0 ] ) ifTrue: [
			chunks add: chunk contents.
			chunk := WriteStream on: String new.
			size := 0 ].
		chunk nextPutAll: name; nextPut: Character lf.
		size := size + nameSize ].
	size > 0 ifTrue: [ chunks add: chunk contents ].
	^ chunks asArray
]

{ #category : 'as yet unclassified' }
PRCEnvironmentService class >> installOn: aDispatcher [
	aDispatcher register: 'Environment.bindings' withSessionDo: [ :parameters :session | self bindings: parameters in: session ]
]
