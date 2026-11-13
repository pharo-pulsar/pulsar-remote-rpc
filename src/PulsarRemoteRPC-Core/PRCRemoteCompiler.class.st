"
Compile locally, evaluate remotely.

Inspector evaluators use a class facade for parsing and styling, but executing code must happen where the receiver lives: a compiled method cannot cross images. I keep Opal's local parsing surface untouched and override only evaluate, sending the source to the owning image and returning the result. Compilation errors go through the usual failBlock; runtime errors surface as remote errors.
"
Class {
	#name : 'PRCRemoteCompiler',
	#superclass : 'OpalCompiler',
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'evaluation' }
PRCRemoteCompiler >> evaluate [
	"Local receivers evaluate as usual. A proxy receiver is evaluated in its owning image: the source travels, never a compiled method."
	| target response status |
	target := self receiver.
	( target isNil or: [ ( PRCRemoteObject isProxy: target ) not ] )
		ifTrue: [ ^ super evaluate ].
	response := target prcConnection remoteEvaluate: self source on: target.
	( response isArray and: [ response size = 2 ] )
		ifFalse: [ ^ self error: 'Invalid remote evaluation response' ].
	status := response first.
	status = 'ok' ifTrue: [ ^ response second ].
	status = 'compileError' ifTrue: [
		^ self failBlock
			ifNil: [ self error: response second ]
			ifNotNil: [ :block | block cull: response second ] ].
	^ self error: response second
]
