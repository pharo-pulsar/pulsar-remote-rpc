"
Raises a raw socket ConnectionClosed at the write boundary after frame encoding. Verifies that PRCConnection converts transport teardown into its expected local lifecycle exception.
"
Class {
	#name : 'PRCWriteCloseFrameFixture',
	#superclass : 'PRCFrame',
	#category : 'PulsarRemoteRPC-Tests',
	#package : 'PulsarRemoteRPC-Tests'
}

{ #category : 'writing' }
PRCWriteCloseFrameFixture >> writeBytes: bytes to: aSocket [

	ConnectionClosed signal: 'Expected socket write failure'
]
