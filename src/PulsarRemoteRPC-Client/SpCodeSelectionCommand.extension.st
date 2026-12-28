Extension { #name : 'SpCodeSelectionCommand' }

{ #category : '*PulsarRemoteRPC-Client' }
SpCodeSelectionCommand >> evaluate: sourceString andDo: resultBlock [
	"Evaluate the expression; lifecycle cancellation aborts without delivering a result."

	resultBlock value: (self context
		evaluate: sourceString
		onCompileError: [ ^ self ]
		onError: [ :e |
			e isExpectedDisconnection ifTrue: [ ^ self ].
			e pass ])
]
