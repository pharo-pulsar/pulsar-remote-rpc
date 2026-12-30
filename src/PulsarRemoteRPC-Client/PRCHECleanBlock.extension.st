Extension { #name : 'PRCHECleanBlock' }

{ #category : '*PulsarRemoteRPC-Client' }
PRCHECleanBlock >> doWriteInto: aWriter [

	compiledBlock writeInto: aWriter
]

{ #category : '*PulsarRemoteRPC-Client' }
PRCHECleanBlock >> value: aBlock [

	compiledBlock := aBlock compiledBlock asExportedLiteral
]
