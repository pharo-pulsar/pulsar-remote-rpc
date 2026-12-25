"
I am the client-side proxy for a compiled method owned by the peer image. PRCConnection selects me for method-tagged exports and for standard CompiledMethod/FFICompiledMethod exports from older peers.

Ordinary browsing proxies need no debugger context: selector, method class, protocol and initial PC come from the peer. I parse source into a local AST and reuse that parse only while its source matches. A cached parse/source remains readable after disconnect. A replacement method has its own remote identity; I do not silently retarget an old reference.

A debugger frame may wrap the same reference in a separate facade with an optional context. That facade uses frame metadata and cached source, retaining the existing debugger PC convention. Attaching a frame never changes the canonical browsing proxy's context. Presentation ASTs do not reproduce the peer's installed Reflectivity state.
"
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

{ #category : 'testing' }
PRCRemoteMethod class >> isMethodClassNamed: aString [
	"Recognize standard method exports from peers predating the method-kind tag."

	^ #('CompiledMethod' 'FFICompiledMethod') includes: aString
]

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
	"Reuse a local parse only while its source matches the current method or frame snapshot."
	| source cached |

	source := self sourceCode.
	source ifNil: [
		ast := nil.
		^ nil ].
	cached := ast.
	(cached notNil and: [ cached sourceCode = source ])
		ifTrue: [ ^ cached ].
	^ ast := self prcParseAst: source
]

{ #category : 'accessing' }
PRCRemoteMethod >> context [
	^ context
]

{ #category : 'accessing' }
PRCRemoteMethod >> context: aContext [

	context := aContext.
	ast := nil
]

{ #category : 'accessing' }
PRCRemoteMethod >> initialPC [

	context ifNotNil: [ ^ 1 ].
	^ self prcConnection invoke: self selector: #initialPC arguments: #()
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

	context ifNotNil: [ ^ context methodClass ].
	^ self prcConnection invoke: self selector: #methodClass arguments: #()
]

{ #category : 'private' }
PRCRemoteMethod >> prcParseAst [

	^ self prcParseAst: self sourceCode
]

{ #category : 'private' }
PRCRemoteMethod >> prcParseAst: sourceString [
	| compiler |

	sourceString ifNil: [ ^ nil ].
	compiler := OpalCompiler new.
	self methodClass ifNotNil: [ :behavior | compiler class: behavior ].
	compiler
		source: sourceString;
		options: #( +optionParseErrors +optionSkipSemanticWarnings ).
	^ [ compiler parse ] on: Error do: [ :e | nil ]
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

	context ifNotNil: [ ^ context protocol ifNil: [ '' ] ].
	^ self prcConnection invoke: self selector: #protocolName arguments: #()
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

	context ifNotNil: [ ^ context selector asSymbol ].
	^ self prcConnection invoke: self selector: #selector arguments: #()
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
	] ifDisconnected: [ ast ifNotNil: [ ast sourceCode ] ]
]
