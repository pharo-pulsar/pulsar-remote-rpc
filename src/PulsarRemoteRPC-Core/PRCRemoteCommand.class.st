"
A command whose compiled subclass is installed once in a target image.

Create a client instance with on: aConnection, supply its inputs, and send remoteExecute. Subclasses implement execute and may override arguments and populateWith: to describe their input state. The default population stores an Array in inputs.

After ensuring installation, the client sends one Command.execute request. The target creates a fresh local instance, resolves each argument through the arriving RPC session, populates the instance, and executes it without exporting a temporary command proxy. Results keep the usual value/proxy semantics. Subclasses may choose the bulk execution lane for bounded background queries.

Hermes transfers the compiled subclass and command-only superclass chain, not arbitrary dependencies or client object memory. Dependencies and runtime layout are validated before installation. Installed classes belong to the target image and are reused after reconnection; connections own only their proxy caches. Command definitions are immutable once installed: automatic hot replacement is deliberately unsupported.
"
Class {
	#name : 'PRCRemoteCommand',
	#superclass : 'Object',
	#instVars : [
		'connection',
		'inputs'
	],
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'instance creation' }
PRCRemoteCommand class >> on: aConnection [

	^ self new
		connection: aConnection;
		yourself
]

{ #category : 'accessing' }
PRCRemoteCommand >> arguments [

	^ inputs ifNil: [ #() ]
]

{ #category : 'accessing' }
PRCRemoteCommand >> connection: aConnection [

	connection := aConnection
]

{ #category : 'private' }
PRCRemoteCommand >> ensureInstalled [

	connection ifNil: [ self error: 'A remote command requires a connection' ].
	^ connection ensureCommandInstalled: self class
]

{ #category : 'execution' }
PRCRemoteCommand >> execute [

	self subclassResponsibility
]

{ #category : 'private' }
PRCRemoteCommand >> executionLane [

	^ nil
]

{ #category : 'accessing' }
PRCRemoteCommand >> populateWith: anArray [

	inputs := anArray
]

{ #category : 'execution' }
PRCRemoteCommand >> remoteExecute [

	^ connection
		executeCommand: self ensureInstalled
		arguments: self arguments
		lane: self executionLane
]
