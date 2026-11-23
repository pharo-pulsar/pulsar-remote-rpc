"
Length-prefixed MessagePack transport: a four-byte unsigned little-endian payload length, then exactly one encoded message. A frame bounds the payload size and reads exactly the announced byte count; it does not interpret object references. PRCConnection uses it for both request and response traffic.
"
Class {
	#name : 'PRCFrame',
	#superclass : 'Object',
	#instVars : [
		'codec',
		'maxFrameSize'
	],
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'accessing' }
PRCFrame >> codec [
	"Answer the wire codec that turns one value tree into frame bytes."

	^ codec
]

{ #category : 'accessing' }
PRCFrame >> codec: aCodec [
	"Set the wire codec. Only swap before frames start crossing the socket; PRCConnection does this once after hello negotiation."

	codec := aCodec
]

{ #category : 'writing' }
PRCFrame >> encodedBytesFor: aValue [
	"Encode one MessagePack payload and reject an empty or oversized frame before any bytes reach the socket. The caller may still roll back object publications on this error."
	| bytes size |
	bytes := codec encode: aValue.
	size := bytes size.
	(size between: 1 and: maxFrameSize) ifFalse: [ PRCFrameError signal: 'Frame exceeds size limit' ].
	^ bytes
]

{ #category : 'initialization' }
PRCFrame >> initialize [
	super initialize.
	codec := PRCMessagePackCodec new.
	maxFrameSize := 1048576
]

{ #category : 'accessing' }
PRCFrame >> maxFrameSize: anInteger [
	(anInteger between: 1 and: 16rFFFFFFFF) ifFalse: [ PRCConfigurationError signal: 'Invalid frame limit' ].
	maxFrameSize := anInteger
]

{ #category : 'reading' }
PRCFrame >> readExactly: count from: socket [
	"Accumulate short socket reads until count bytes arrive. A zero-byte read means the connection closed within a frame and is an error, not an empty payload."
	| bytes offset received |
	bytes := ByteArray new: count.
	offset := 1.
	[ offset <= count ] whileTrue: [
		received := socket receiveDataInto: bytes startingAt: offset.
		received = 0 ifTrue: [ ConnectionClosed signal: 'Socket closed during frame' ].
		offset := offset + received ].
	^ bytes
]

{ #category : 'reading' }
PRCFrame >> readExactly: count from: socket timeoutSeconds: seconds [
	| bytes offset received |
	bytes := ByteArray new: count.
	offset := 1.
	[ offset <= count ] whileTrue: [
		received := socket receiveDataSignallingTimeout: seconds into: bytes startingAt: offset.
		received = 0 ifTrue: [ ConnectionClosed signal: 'Socket closed during handshake' ].
		offset := offset + received ].
	^ bytes
]

{ #category : 'reading' }
PRCFrame >> readFrom: socket [
	| header size bytes |
	header := self readExactly: 4 from: socket.
	size := 0.
	1 to: 4 do: [ :index | size := size + ((header at: index) bitShift: (index - 1) * 8) ].
	(size between: 1 and: maxFrameSize) ifFalse: [ PRCFrameError signal: 'Frame exceeds size limit' ].
	bytes := self readExactly: size from: socket.
	^ codec decode: bytes
]

{ #category : 'reading' }
PRCFrame >> readFrom: socket timeoutSeconds: seconds [
	| header size |
	header := self readExactly: 4 from: socket timeoutSeconds: seconds.
	size := 0.
	1 to: 4 do: [ :index | size := size + ((header at: index) bitShift: (index - 1) * 8) ].
	(size between: 1 and: maxFrameSize) ifFalse: [ PRCFrameError signal: 'Frame exceeds size limit' ].
	^ codec decode: (self readExactly: size from: socket timeoutSeconds: seconds)
]

{ #category : 'writing' }
PRCFrame >> write: aValue to: socket [
	self writeBytes: (self encodedBytesFor: aValue) to: socket
]

{ #category : 'writing' }
PRCFrame >> writeBytes: bytes to: socket [
	"Write length and payload together. Separate small writes can interact with
	 TCP delayed acknowledgements and add tens of milliseconds per RPC."
	| size packet |
	size := bytes size.
	(size between: 1 and: maxFrameSize) ifFalse: [ PRCFrameError signal: 'Frame exceeds size limit' ].
	packet := ByteArray new: size + 4.
	1 to: 4 do: [ :index | packet at: index put: ((size bitShift: (index - 1) * -8) bitAnd: 16rFF) ].
	packet replaceFrom: 5 to: size + 4 with: bytes startingAt: 1.
	socket sendData: packet
]
