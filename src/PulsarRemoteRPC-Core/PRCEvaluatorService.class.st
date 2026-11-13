"
Evaluate source text against an object owned by this image.

The peer compiles the source locally with the real receiver and runs it there, so evaluated code never crosses images as a compiled method. Answers a two element array: a status tag and either the result or a compilation error message.
"
Class {
	#name : 'PRCEvaluatorService',
	#superclass : 'Object',
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'as yet unclassified' }
PRCEvaluatorService class >> evaluate: parameters in: session [
	| target source compiler result value |
	target := parameters at: 'receiver'.
	source := parameters at: 'source'.
	( target isNil or: [ source isString not ] )
		ifTrue: [ self error: 'Invalid evaluation request' ].
	compiler := target isBehavior
		ifTrue: [ target compiler ]
		ifFalse: [ target class compiler ].
	compiler
		receiver: target;
		isScripting: true;
		source: source;
		failBlock: [ :error |
			^ Array with: 'compileError' with: (
				[ error messageText asString ] on: Error do: [ :ignored | 'Compilation error' ] ) ].
	result := compiler evaluate.
	"Copy leaves; objects travel as one reference so the client gets the object itself, not a container snapshot."
	value := ( PRCObjectService isCopyValueLeaf: result )
		ifTrue: [ result ]
		ifFalse: [ session export: result ].
	^ Array with: 'ok' with: value
]

{ #category : 'as yet unclassified' }
PRCEvaluatorService class >> installOn: aDispatcher [
	aDispatcher register: 'Evaluator.evaluate' withSessionDo: [ :parameters :session | self evaluate: parameters in: session ]
]
