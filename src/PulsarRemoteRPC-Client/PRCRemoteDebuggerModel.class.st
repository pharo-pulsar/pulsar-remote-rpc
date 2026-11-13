Class {
	#name : 'PRCRemoteDebuggerModel',
	#superclass : 'PulsarDebuggerModel',
	#category : 'PulsarRemoteRPC-Client',
	#package : 'PulsarRemoteRPC-Client'
}

{ #category : 'accessing' }
PRCRemoteDebuggerModel >> entity: aDebugSession [
	actionModel := PRCDebuggerClientModel on: aDebugSession.
	entity := aDebugSession
]

{ #category : 'accessing' }
PRCRemoteDebuggerModel >> stack [
	^ stack ifNil: [
		stack := (self actionModel filterStack: self session frames)
			collect: [ :each |
				PRCRemoteContextModel
					newEnvironment: self environmentModel
					debuggerModel: self
					context: each ] ]
]
