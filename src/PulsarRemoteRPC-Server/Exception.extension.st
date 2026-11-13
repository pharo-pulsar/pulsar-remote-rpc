Extension { #name : 'Exception' }

{ #category : '*PulsarRemoteRPC-Server' }
Exception >> remoteDebugSession [
	"Answer a client-side remote debug session for this error, or nil.
	 Only remote errors override this."
	^ nil
]
