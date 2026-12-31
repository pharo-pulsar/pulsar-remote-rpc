"
Creates a target-owned scripting scope for one remote Playground.

execute deliberately returns the fresh command instance. Its compile: and evaluateMethod: messages separate compilation errors from live execution so debugger Return values remain ordinary RPC results. Target-local WorkspaceVariables retain values between evaluations; Spec and NewTools are not required in the target.
"
Class {
	#name : 'PRCPlaygroundCommand',
	#superclass : 'PRCRemoteCommand',
	#instVars : [
		'bindings'
	],
	#category : 'PulsarRemoteRPC-Client',
	#package : 'PulsarRemoteRPC-Client'
}

{ #category : 'binding' }
PRCPlaygroundCommand >> bindingOf: aName [

	^ bindings associationAt: aName asSymbol ifAbsent: [
		bindings add: (WorkspaceVariable key: aName asSymbol).
		bindings associationAt: aName asSymbol ]
]

{ #category : 'binding' }
PRCPlaygroundCommand >> bindingValueAt: aName [

	^ bindings at: aName asSymbol
]

{ #category : 'binding' }
PRCPlaygroundCommand >> bindings [

	^ bindings
]

{ #category : 'binding' }
PRCPlaygroundCommand >> canAddBindingOf: aName [

	^ aName notEmpty and: [ aName first isUppercase not ]
]

{ #category : 'evaluation' }
PRCPlaygroundCommand >> compile: sourceString [

	^ [ self compileMethod: sourceString ]
		on: Error do: [ :e |
			(PRCEvaluatorService isCompilationError: e)
				ifTrue: [ e messageText asString ]
				ifFalse: [ e pass ] ]
]

{ #category : 'private' }
PRCPlaygroundCommand >> compileMethod: sourceString [
	| compiler result |

	compiler := OpalCompiler new
		isScripting: true;
		requestor: self;
		logged: false;
		permitFaulty: false;
		permitUndeclared: false;
		source: sourceString;
		yourself.
	result := compiler doCompile.
	result isError ifTrue: [
		(result ast allNotices select: [ :each | each isErrorOn: compiler ])
			sorted first signalError ].
	^ result compiledMethod
]

{ #category : 'evaluation' }
PRCPlaygroundCommand >> evaluateMethod: aMethod [

	^ nil withArgs: #() executeMethod: aMethod
]

{ #category : 'execution' }
PRCPlaygroundCommand >> execute [

	^ self
]

{ #category : 'binding' }
PRCPlaygroundCommand >> hasBindingOf: aName [

	^ bindings includesKey: aName asSymbol
]

{ #category : 'initialization' }
PRCPlaygroundCommand >> initialize [

	super initialize.
	bindings := Dictionary new
]

{ #category : 'binding' }
PRCPlaygroundCommand >> needRequestorScope [

	^ true
]

{ #category : 'binding' }
PRCPlaygroundCommand >> removeAllBindings [

	bindings removeAll
]

{ #category : 'binding' }
PRCPlaygroundCommand >> removeBindingNamed: aName [

	bindings removeKey: aName asSymbol ifAbsent: [ ]
]
