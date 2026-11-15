Extension { #name : 'OupsDebugRequest' }

{ #category : '*PulsarRemoteRPC-Client' }
OupsDebugRequest >> exception: anException [

	exception := anException.
	exception remoteDebugSession 
		ifNotNil: [ :aDebugSession | debugSession := aDebugSession ]
]
