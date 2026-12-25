Extension { #name : 'PRCRemoteClass' }

{ #category : '*PulsarRemoteRPC-Client' }
PRCRemoteClass >> systemIconName [
	"Class-row icons belong to the client, not the peer's optional Morphic packages."

	^ self inspectorIconName
]
