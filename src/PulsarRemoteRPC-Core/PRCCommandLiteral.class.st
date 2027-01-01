"
An installation-only Hermes literal adapter for references to an anonymous remote command class or one of its methods. It preserves target-local bindings without publishing the command name in the target environment. Instances are discarded after method reconstruction.
"
Class {
	#name : 'PRCCommandLiteral',
	#superclass : 'Object',
	#instVars : [
		'value',
		'selector'
	],
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'converting' }
PRCCommandLiteral >> asLiteralIn: anEnvironment [

	selector ifNil: [ ^ value ].
	(value == anEnvironment newClass and: [
		selector = anEnvironment newSelector ])
		ifTrue: [ ^ anEnvironment newMethod ].
	^ value methodDictionary at: selector
]

{ #category : 'accessing' }
PRCCommandLiteral >> selector: aSelector [

	selector := aSelector
]

{ #category : 'accessing' }
PRCCommandLiteral >> value: anObject [

	value := anObject
]
