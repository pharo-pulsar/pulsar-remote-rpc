Class {
	#name : 'PRCProxyPrintingTest',
	#superclass : 'TestCase',
	#category : 'PulsarRemoteRPC-Tests',
	#package : 'PulsarRemoteRPC-Tests'
}

{ #category : 'testing' }
PRCProxyPrintingTest >> invoke: anObject selector: aSelector arguments: anArray [

	self fail: 'Printing an unavailable proxy must not invoke RPC'
]

{ #category : 'testing' }
PRCProxyPrintingTest >> isRunning [

	^ false
]

{ #category : 'helpers' }
PRCProxyPrintingTest >> newUnavailableProxyOf: aProxyClass named: aName [
	| reference |

	reference := PRCReference session: 'test' owner: 'peer' id: 1
		metadata: (Dictionary newFrom: { 'className' -> aName }).
	^ aProxyClass on: self reference: reference
]

{ #category : 'tests' }
PRCProxyPrintingTest >> testDisconnectDuringInspectionReturnsLocalFallback [
	| connection proxy reference |

	connection := PRCProxyCloseRaceFixture new.
	reference := PRCReference session: 'test' owner: 'peer' id: 1
		metadata: (Dictionary newFrom: { 'className' -> 'PrintingFixture' }).
	proxy := PRCRemoteObject on: connection reference: reference.
	self assert: proxy class identicalTo: PRCRemoteObject.
	self assert: proxy allSelectorsToTestInMethodFinder isEmpty.
	self assert: connection invocations equals: 2.
	self should: [ proxy prcInspect: [ Error signal: 'Not a disconnect' ] ifDisconnected: [ nil ] ]
		raise: Error
]

{ #category : 'tests' }
PRCProxyPrintingTest >> testUnavailableClassFacadesNeverForward [
	| facade meta |

	facade := self newUnavailableProxyOf: PRCRemoteClass named: 'Object'.
	meta := self newUnavailableProxyOf: PRCRemoteClass named: 'Object class'.
	self assert: facade class identicalTo: PRCRemoteClass.
	self assert: meta class identicalTo: Metaclass.
	self assert: facade superclass isNil.
	self assert: meta superclass isNil
]

{ #category : 'tests' }
PRCProxyPrintingTest >> testUnavailableInspectionNeverForwards [
	| proxy |

	proxy := self newUnavailableProxyOf: PRCRemoteObject named: 'PrintingFixture'.
	self assert: proxy class identicalTo: PRCRemoteObject.
	self assert: proxy allInspectorNodes isEmpty.
	self assert: proxy allModelInspectorNodes isEmpty.
	self assert: proxy inspectorNodes isEmpty.
	self assert: proxy inspectorIconName isNil.
	self assert: proxy allSelectorsToTestInMethodFinder isEmpty
]

{ #category : 'tests' }
PRCProxyPrintingTest >> testUnavailableMethodUsesOnlyCachedSource [
	| method context |

	method := self newUnavailableProxyOf: PRCRemoteMethod named: 'CompiledMethod'.
	self assert: method sourceCode isNil.
	context := PRCRemoteContext on: nil descriptor: (Dictionary newFrom: {
		'frameId' -> 1. 'index' -> 1. 'class' -> 'Object'. 'selector' -> 'yourself' }).
	method context: context.
	self assert: method sourceCode isNil.
	context metadata at: #frameValues put: (Dictionary newFrom: { 'source' -> 'yourself ^ self' }).
	self assert: method sourceCode equals: 'yourself ^ self'.
	self assert: (String streamContents: [ :stream | method printOn: stream ])
		equals: 'Object>>yourself'
]

{ #category : 'tests' }
PRCProxyPrintingTest >> testUnavailablePrintingNeverForwards [
	| reference proxy |

	reference := PRCReference session: 'test' owner: 'peer' id: 1
		metadata: (Dictionary newFrom: { 'className' -> 'PrintingFixture' }).
	proxy := PRCRemoteObject on: self reference: reference.
	self assert: proxy printString equals: 'a remote PrintingFixture (unavailable)'.
	self assert: proxy stDisplayString equals: proxy printString.
	self assert: (String streamContents: [ :stream | proxy printOn: stream ])
		equals: proxy printString
]
