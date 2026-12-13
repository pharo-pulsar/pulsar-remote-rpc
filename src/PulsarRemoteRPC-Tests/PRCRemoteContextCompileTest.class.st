Class {
	#name : 'PRCRemoteContextCompileTest',
	#superclass : 'TestCase',
	#instVars : [
		'response',
		'callNames',
		'parameters',
		'notices',
		'session',
		'context'
	],
	#category : 'PulsarRemoteRPC-Tests',
	#package : 'PulsarRemoteRPC-Tests'
}

{ #category : 'testing' }
PRCRemoteContextCompileTest >> call: methodName with: parameterDictionary timeoutMilliseconds: milliseconds [

	callNames add: methodName.
	parameters := parameterDictionary.
	^ response
]

{ #category : 'testing' }
PRCRemoteContextCompileTest >> forgetDebugCleanup: aSession [
]

{ #category : 'testing' }
PRCRemoteContextCompileTest >> forgetRemoteDebugSession: aSession [

	^ self
]

{ #category : 'testing' }
PRCRemoteContextCompileTest >> registerRemoteDebugSession: aSession [

	^ self
]

{ #category : 'testing' }
PRCRemoteContextCompileTest >> remoteClassNamed: aName ifAbsent: aBlock [

	^ PRCContextEditFixture
]

{ #category : 'running' }
PRCRemoteContextCompileTest >> setUp [

	super setUp.
	response := Dictionary newFrom: { 'ok' -> true }.
	callNames := OrderedCollection new.
	notices := PRCContextEditNotifications new.
	session := PRCRemoteDebugSession
		on: (Dictionary newFrom: { 'sessionId' -> 'context-compile-test'. 'requestId' -> 1 })
		connection: self.
	context := PRCRemoteContext on: session descriptor: (Dictionary newFrom: {
		'frameId' -> 1. 'index' -> 1. 'class' -> 'PRCContextEditFixture'.
		'selector' -> 'editValue'. 'side' -> 'instance' }).
	context metadata at: #frameValues put: (Dictionary newFrom: {
		'source' -> (PRCContextEditFixture methodDictionary at: #editValue) sourceCode })
]

{ #category : 'tests' }
PRCRemoteContextCompileTest >> testCompilerErrorIsReported [

	response := Dictionary newFrom: {
		'ok' -> false. 'code' -> 'SyntaxError'. 'message' -> 'Expected an expression' }.
	self deny: (session recompileMethodTo: 'editValue ^ ('
		inContext: context notifying: notices force: false).
	self assert: notices messages last equals: 'Expected an expression'
]

{ #category : 'tests' }
PRCRemoteContextCompileTest >> testConflictDoesNotReadAndOverwriteNewerRevision [

	response := Dictionary newFrom: {
		'ok' -> false. 'code' -> 'Conflict'. 'message' -> 'Newer peer source' }.
	self deny: (session recompileMethodTo: 'editValue ^ 42'
		inContext: context notifying: notices force: false).
	self assert: callNames asArray equals: #('Methods.compile').
	self assert: (notices messages last includesSubstring: 'Reload or merge')
]

{ #category : 'tests' }
PRCRemoteContextCompileTest >> testDisplayedRevisionIsUsedForCompilation [

	self assert: (session recompileMethodTo: 'editValue ^ 42'
		inContext: context notifying: notices force: false).
	self assert: callNames asArray equals: #('Methods.compile').
	self assert: (parameters at: 'expectedRevision')
		equals: (SHA256 hashMessage: context sourceCode utf8Encoded) hex.
	self assert: (parameters at: 'selector') equals: 'editValue'.
	self assert: (parameters at: 'side') equals: 'instance'.
	self assert: (parameters at: 'source') equals: 'editValue ^ 42'
]

{ #category : 'tests' }
PRCRemoteContextCompileTest >> testEndedSessionDoesNotCompile [

	session markEnded.
	self deny: (session recompileMethodTo: 'editValue ^ 42'
		inContext: context notifying: notices force: false).
	self assert: callNames isEmpty.
	self assert: (notices messages last includesSubstring: 'no longer live')
]

{ #category : 'tests' }
PRCRemoteContextCompileTest >> testForceDoesNotBypassRevisionConflict [

	response := Dictionary newFrom: { 'ok' -> false. 'code' -> 'Conflict' }.
	self deny: (session recompileMethodTo: 'editValue ^ 42'
		inContext: context notifying: notices force: true).
	self assert: callNames asArray equals: #('Methods.compile')
]

{ #category : 'tests' }
PRCRemoteContextCompileTest >> testInvalidCompileResponseIsReported [

	response := 'invalid'.
	self deny: (session recompileMethodTo: 'editValue ^ 42'
		inContext: context notifying: notices force: false).
	self assert: notices messages last equals: 'Invalid remote compile result'
]
