"
Verifies that unavailable remote proxies can be printed by tools without invoking RPC or recursively forwarding missing ProtoObject printing methods.
"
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
