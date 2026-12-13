Class {
	#name : 'PRCContextEditSessionStub',
	#superclass : 'Object',
	#instVars : [
		'live',
		'compileResult',
		'compileCount',
		'restartCount',
		'inputContext',
		'inputSource',
		'nextFrames',
		'currentFrames',
		'failRestart'
	],
	#category : 'PulsarRemoteRPC-Tests',
	#package : 'PulsarRemoteRPC-Tests'
}

{ #category : 'accessing' }
PRCContextEditSessionStub >> compileCount [

	^ compileCount
]

{ #category : 'testing' }
PRCContextEditSessionStub >> compileResult: aBoolean [

	compileResult := aBoolean
]

{ #category : 'testing' }
PRCContextEditSessionStub >> failRestart: aBoolean [

	failRestart := aBoolean
]

{ #category : 'accessing' }
PRCContextEditSessionStub >> frames [

	^ currentFrames
]

{ #category : 'testing' }
PRCContextEditSessionStub >> frames: aCollection [

	currentFrames := aCollection
]

{ #category : 'initialization' }
PRCContextEditSessionStub >> initialize [

	super initialize.
	live := true.
	compileResult := true.
	compileCount := 0.
	restartCount := 0.
	currentFrames := #().
	nextFrames := #().
	failRestart := false
]

{ #category : 'accessing' }
PRCContextEditSessionStub >> inputContext [

	^ inputContext
]

{ #category : 'accessing' }
PRCContextEditSessionStub >> inputSource [

	^ inputSource
]

{ #category : 'accessing' }
PRCContextEditSessionStub >> isLive [

	^ live
]

{ #category : 'accessing' }
PRCContextEditSessionStub >> live: aBoolean [

	live := aBoolean
]

{ #category : 'testing' }
PRCContextEditSessionStub >> nextFrames: aCollection [

	nextFrames := aCollection
]

{ #category : 'operations' }
PRCContextEditSessionStub >> notifyRemoteCompileError: aString notifying: aNotifier [

	aNotifier ifNotNil: [ aNotifier notify: aString at: 1 in: nil ].
	^ false
]

{ #category : 'operations' }
PRCContextEditSessionStub >> recompileMethodTo: sourceString inContext: contextObject notifying: notifierObject force: forceBoolean [

	compileCount := compileCount + 1.
	inputContext := contextObject.
	inputSource := sourceString.
	compileResult ifFalse: [
		self notifyRemoteCompileError: 'Syntax error in edited source' notifying: notifierObject ].
	^ compileResult
]

{ #category : 'operations' }
PRCContextEditSessionStub >> restart: aContext [

	restartCount := restartCount + 1.
	failRestart ifTrue: [ PRCDebugTargetUnknown signal: 'The selected frame is stale' ].
	currentFrames := nextFrames
]

{ #category : 'accessing' }
PRCContextEditSessionStub >> restartCount [

	^ restartCount
]
