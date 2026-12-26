Extension { #name : 'PRCRemoteMethod' }

{ #category : '*PulsarRemoteRPC-Client' }
PRCRemoteMethod >> hasFlag [
	
	^ self sendsAnySelectorOf: #(flag:)
]

{ #category : '*PulsarRemoteRPC-Client' }
PRCRemoteMethod >> hasPragmas [

	^ self pragmas notEmpty
]
