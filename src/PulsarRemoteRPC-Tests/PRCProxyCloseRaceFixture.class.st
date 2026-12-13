"
A connection double that appears live until the first invocation, then raises PRCConnectionClosed. It exercises inspection's check/use disconnect race without sockets.
"
Class {
	#name : 'PRCProxyCloseRaceFixture',
	#superclass : 'Object',
	#instVars : [
		'invocations'
	],
	#category : 'PulsarRemoteRPC-Tests',
	#package : 'PulsarRemoteRPC-Tests'
}

{ #category : 'accessing' }
PRCProxyCloseRaceFixture >> invocations [

	^ invocations ifNil: [ 0 ]
]

{ #category : 'testing' }
PRCProxyCloseRaceFixture >> invoke: anObject selector: aSelector arguments: anArray [

	invocations := self invocations + 1.
	PRCConnectionClosed signal: 'Disconnected between check and invocation'
]

{ #category : 'testing' }
PRCProxyCloseRaceFixture >> isRunning [

	^ true
]

{ #category : 'testing' }
PRCProxyCloseRaceFixture >> remoteClassNamed: aName ifAbsent: aBlock [

	^ aBlock value
]
