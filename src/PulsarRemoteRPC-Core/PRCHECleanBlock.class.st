"
A Hermes literal adapter for Pharo clean block closures. Rebuilds the closure from its target-local compiled block; never transfers a client closure or captured receiver.
"
Class {
	#name : 'PRCHECleanBlock',
	#superclass : 'HEExportedLiteral',
	#instVars : [
		'compiledBlock'
	],
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'accessing' }
PRCHECleanBlock class >> tag [

	^ 240
]

{ #category : 'reading' }
PRCHECleanBlock >> asLiteralIn: anEnvironment [

	^ CleanBlockClosure compiledBlock: (compiledBlock asLiteralIn: anEnvironment)
]

{ #category : 'reading' }
PRCHECleanBlock >> doReadFrom: aReader [

	compiledBlock := HEExportedLiteral readFrom: aReader
]
