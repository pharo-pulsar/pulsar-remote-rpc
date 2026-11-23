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
	"Evaluate source against the real receiver with the portable evaluator API. Target images may ship an OpalCompiler without evaluate or failBlock:; OpalEvaluator is the stable entry point: it compiles a DoIt, executes it with the receiver, and signals compilation errors."
	| target source evaluator result value |
	target := parameters at: 'receiver'.
	source := parameters at: 'source'.
	( target isNil or: [ source isString not ] )
		ifTrue: [ PRCInvalidParametersError signal: 'Invalid evaluation request' ].
	evaluator := OpalEvaluator new.
	evaluator receiver: target.
	[ result := evaluator evaluate: source ]
		on: Error do: [ :error |
			( self isCompilationError: error )
				ifTrue: [ ^ Array with: 'compileError' with: (
					[ error messageText asString ] on: Error do: [ :ignored | 'Compilation error' ] ) ].
			error pass ].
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

{ #category : 'as yet unclassified' }
PRCEvaluatorService class >> isCompilationError: anError [
	"Compilation failures arrive as different classes across Opal builds; runtime errors must keep propagating."
	| name |
	name := anError class name asString.
	^ ( ( name includesSubstring: 'CodeError' )
		or: [ ( name includesSubstring: 'Compilation' )
		or: [ ( name includesSubstring: 'Syntax' )
		or: [ name includesSubstring: 'Undeclared' ] ] ] )
]
