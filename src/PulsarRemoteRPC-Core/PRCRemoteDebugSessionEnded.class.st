"
Announces the single live-to-ended transition of a client-side PRCRemoteDebugSession. Remote debugger presenters subscribe to close their windows without sending another peer command.
"
Class {
	#name : 'PRCRemoteDebugSessionEnded',
	#superclass : 'Announcement',
	#instVars : [
		'session'
	],
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'accessing' }
PRCRemoteDebugSessionEnded >> session [

	^ session
]

{ #category : 'accessing' }
PRCRemoteDebugSessionEnded >> session: aSession [

	session := aSession
]
