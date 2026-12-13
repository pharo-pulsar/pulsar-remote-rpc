Class {
	#name : 'PRCRemoteMethod',
	#superclass : 'PRCRemoteObject',
	#instVars : [
		'context',
		'ast'
	],
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'instance creation' }
PRCRemoteMethod class >> on: aContext remote: aProxy [
	| instance |
	instance := PRCRemoteMethod basicNew.
	instance prcInitializeOn: aProxy prcConnection reference: aProxy prcReference.
	instance context: aContext.
	^ instance
]

{ #category : 'proxy protocol' }
PRCRemoteMethod class >> proxyProtocolSelectors [

	^ super proxyProtocolSelectors , #( #ast #context #context: #hasPragmas #initialPC #isCompiledBlock #isCompiledMethod #method #methodClass #printOn: #protocolName #revision #selector #sourceCode )
]

{ #category : 'accessing' }
PRCRemoteMethod >> ast [
	^ ast ifNil: [ ast := self prcParseAst ]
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
PRCRemoteMethod >> method [
	"Answer the receiving method; the proxy is its own facade."
	^ self
]

{ #category : 'accessing' }
PRCRemoteMethod >> methodClass [
	^ context methodClass
]

{ #category : 'accessing' }
PRCRemoteMethod >> prcParseAst [
	| compiler |
	self sourceCode ifNil: [ ^ nil ].
	compiler := OpalCompiler new.
	self methodClass ifNotNil: [ :behavior | compiler class: behavior ].
	compiler source: self sourceCode.
	compiler options: #( +optionParseErrors +optionSkipSemanticWarnings ).
	^ [ compiler parse ] on: Error do: [ :ignored | nil ]
]

{ #category : 'printing' }
PRCRemoteMethod >> printOn: aStream [
	"Only local frame metadata may refine the local proxy description."

	(context notNil and: [
		(PRCRemoteObject localClassOf: context) canUnderstand: #prcMethodPrintString ])
		ifFalse: [ ^ super printOn: aStream ].
	aStream nextPutAll: context prcMethodPrintString
]

{ #category : 'accessing' }
PRCRemoteMethod >> protocolName [
	^ context protocol ifNil: [ '' ]
]

{ #category : 'accessing' }
PRCRemoteMethod >> revision [
	| source |
	source := self sourceCode.
	source ifNil: [ ^ nil ].
	^ ( SHA256 hashMessage: source utf8Encoded ) hex
]

{ #category : 'accessing' }
PRCRemoteMethod >> selector [
	^ context selector asSymbol
]

{ #category : 'accessing' }
PRCRemoteMethod >> sourceCode [
	| cachedSource |

	cachedSource := context ifNotNil: [
		((PRCRemoteObject localClassOf: context) canUnderstand: #prcCachedSourceCode)
			ifTrue: [ context prcCachedSourceCode ]
			ifFalse: [ nil ] ].
	cachedSource ifNotNil: [ ^ cachedSource ].
	^ self prcInspect: [
		(context ifNotNil: [ context sourceCode ]) ifNil: [
			self prcConnection invoke: self selector: #sourceCode arguments: #() ]
	] ifDisconnected: [ nil ]
]
