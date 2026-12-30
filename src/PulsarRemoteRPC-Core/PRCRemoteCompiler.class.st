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
	^ self evaluateWithErrorsDo: ( self failBlock ifNil: [ [ :error | self error: error asString ] ] )
]

{ #category : 'evaluation' }
PRCRemoteCompiler >> evaluateWithErrorsDo: anErrorBlock [
	"Proxy receivers evaluate in their owning image; the notice block receives the remote
	 compilation error message. Local receivers use the portable local path."
	| target response status |
	target := self receiver.
	( target isNil or: [ ( PRCRemoteObject isProxy: target ) not ] )
		ifTrue: [ ^ super evaluateWithErrorsDo: anErrorBlock ].
	response := target prcConnection remoteEvaluate: self source on: target.
	( response isArray and: [ response size = 2 ] )
		ifFalse: [ ^ PRCMessageError signal: 'Invalid remote evaluation response' ].
	status := response first.
	status = 'ok' ifTrue: [ ^ response second ].
	status = 'compileError' ifTrue: [ ^ anErrorBlock cull: response second ].
	^ self error: response second
]

{ #category : 'compilation' }
PRCRemoteCompiler >> install [
	"Compile and install in the owning image, returning its real method proxy."
	| target remoteCompiler response |

	target := self methodClass.
	
	(PRCRemoteObject isProxy: target) 
		ifFalse: [ ^ super install ].
		
	remoteCompiler := target prcConnection
		invoke: target
		selector: #compiler
		arguments: #().
	
	remoteCompiler
		source: self source;
		permitUndeclared: self permitUndeclared;
		logged: self logged;
		changeStamp: self changeStamp;
		protocol: (self protocol ifNotNil: [ :each | each isString
			ifTrue: [ each ]
			ifFalse: [ each name asString ] ]);
		priorMethod: self priorMethod.
	
	response := target prcConnection
		remoteEvaluate: 'self install'
		on: remoteCompiler.
	
	response first = 'ok' ifTrue: [ ^ response second ].
	
	self requestor ifNil: [ self error: response second ].
	self requestor
		notify: response second
		at: 1
		in: self source.
	
	^ nil
]
