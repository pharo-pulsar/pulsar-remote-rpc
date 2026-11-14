Class {
	#name : 'PRCRemoteMethod',
	#superclass : 'Object',
	#instVars : [
		'context',
		'ast'
	],
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'accessing' }
PRCRemoteMethod class >> on: aContext [
	^ self basicNew
		context: aContext;
		yourself
]

{ #category : 'accessing' }
PRCRemoteMethod >> ast [
	^ ast ifNil: [ ast := self parseAst ]
]

{ #category : 'accessing' }
PRCRemoteMethod >> context [
	^ context
]

{ #category : 'accessing' }
PRCRemoteMethod >> context: aContext [
	context := aContext
]

{ #category : 'accessing' }
PRCRemoteMethod >> initialPC [
	^ 1
]

{ #category : 'accessing' }
PRCRemoteMethod >> isCompiledBlock [
	^ false
]

{ #category : 'accessing' }
PRCRemoteMethod >> isCompiledMethod [
	^ true
]

{ #category : 'accessing' }
PRCRemoteMethod >> methodClass [
	^ context methodClass
]

{ #category : 'accessing' }
PRCRemoteMethod >> parseAst [
	| compiler |
	self sourceCode ifNil: [ ^ nil ].
	compiler := OpalCompiler new.
	self methodClass ifNotNil: [ :behavior | compiler class: behavior ].
	compiler source: self sourceCode.
	compiler options: #( +optionParseErrors +optionSkipSemanticWarnings ).
	^ [ compiler parse ] on: Error do: [ :ignored | nil ]
]

{ #category : 'accessing' }
PRCRemoteMethod >> printOn: aStream [
	aStream nextPutAll: self methodClass name asString , '>>' , self selector asString
]

{ #category : 'accessing' }
PRCRemoteMethod >> protocolName [
	^ context protocol ifNil: [ '' ]
]

{ #category : 'accessing' }
PRCRemoteMethod >> selector [
	^ context selector
]

{ #category : 'accessing' }
PRCRemoteMethod >> sourceCode [
	^ context sourceCode
]
