"
A command whose compiled direct subclass is installed anonymously in an RPC connection.

Create a client instance with on: aConnection, supply its inputs, and send remoteExecute. Subclasses implement execute and may override arguments and populateWith: to describe their input state. The default population stores an Array in inputs.

After ensuring installation, one Command.execute request creates, populates and executes a fresh target-local instance. Results keep the usual value/proxy semantics; a factory may deliberately return its instance as a retained scripting scope. The bulk lane remains available for bounded background queries.

Hermes transfers one direct subclass, not a hierarchy, dependencies or client object memory. The target validates compatibility and literals, silently creates an anonymous subclass of its existing PRCRemoteCommand, and retains it in the arriving connection's dictionary. Installation writes no source history and publishes no class or package.

Ordinary connection cleanup releases the registry. Controlled image saving transfers it through the ticket-owned save service to the reconnecting session. Cold image startup discards the interrupted transfer. Command definitions remain immutable within a session; automatic hot replacement is unsupported.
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
