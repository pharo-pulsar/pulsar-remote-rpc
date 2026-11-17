Class {
	#name : 'PRCHandshakeTest',
	#superclass : 'TestCase',
	#category : 'PulsarRemoteRPC-Tests',
	#package : 'PulsarRemoteRPC-Tests'
}

{ #category : 'as yet unclassified' }
PRCHandshakeTest >> connectToTestServer [
	| socket |
	socket := Socket newTCP: SocketAddressInformation addressFamilyINET4.
	socket connectTo: ( NetNameResolver addressForName: '127.0.0.1' ) port: 19999.
	^ socket
]

{ #category : 'as yet unclassified' }
PRCHandshakeTest >> helloMapCodecs: codecNames [
	^ Dictionary newFrom: {
		  ( 'kind' -> 'hello' ).
		  ( 'version' -> PRCConnection protocolVersion ).
		  ( 'endpoint' -> UUID new asString ).
		  ( 'codecs' -> codecNames ).
		  ( 'shape' -> PRCConnection wireShapeFingerprint ) }
]

{ #category : 'as yet unclassified' }
PRCHandshakeTest >> receiveFrameBodyOn: socket size: size [
	| body offset received |
	body := ByteArray new: size.
	offset := 1.
	[ offset <= size ] whileTrue: [
		received := socket receiveDataInto: body startingAt: offset.
		received = 0 ifTrue: [ self fail: 'connection died before the frame was complete' ].
		offset := offset + received ].
	^ body
]

{ #category : 'as yet unclassified' }
PRCHandshakeTest >> receiveFrameSizeOn: socket [
	| header size |
	header := ByteArray new: 4.
	socket receiveDataInto: header startingAt: 1.
	size := 0.
	1 to: 4 do: [ :i | size := size + ((header at: i) bitShift: (i - 1) * 8) ].
	^ size
]

{ #category : 'as yet unclassified' }
PRCHandshakeTest >> sendFrameOn: socket bytes: payload [
	"Write one length-prefixed frame: 4-byte little-endian body length, then body."

	| packet |
	packet := ByteArray new: payload size + 4.
	1 to: 4 do: [ :i | packet at: i put: ((payload size bitShift: (i - 1) * -8) bitAnd: 16rFF) ].
	packet replaceFrom: 5 to: payload size + 4 with: payload startingAt: 1.
	socket sendData: packet
]

{ #category : 'as yet unclassified' }
PRCHandshakeTest >> testHelloMessageAfterHelloIsRejected [
	"A hello mid-session used to kill the socket with nothing on the wire: the
	 session saw only a teardown. The connection must answer the protocol error
	 with a failure frame the peer can decode in the negotiated codec. The
	 server may also announce its class/method subscriptions in the same
	 window, so frames are read until the refusal arrives rather than at a
	 fixed position."

	| bootstrap socket serverHello refusal attempt helloAgain |
	bootstrap := PRCMessagePackCodec new.
	self withTestServerDo: [
		socket := self connectToTestServer.
		[
			self sendFrameOn: socket bytes: ( bootstrap encode: ( self helloMapCodecs: #( 'soil' 'ston' 'msgpack' ) ) ).
			serverHello := bootstrap decode: ( self receiveFrameBodyOn: socket size: ( self receiveFrameSizeOn: socket ) ).
			self assert: ( ( serverHello at: 'kind' ) = 'hello' ) description: 'first frame must be the server hello'.
			helloAgain := PRCHelloMessage
				version: PRCConnection protocolVersion
				endpoint: UUID new asString
				codecNames: #( 'soil' 'ston' 'msgpack' )
				shape: PRCConnection wireShapeFingerprint.
			self sendFrameOn: socket bytes: ( PRCSoilCodec new encode: helloAgain ).
			refusal := nil.
			attempt := 0.
			[ refusal isNil and: [ attempt < 4 ] ] whileTrue: [ | frameValue |
				frameValue := [ PRCSoilCodec new decode: ( self receiveFrameBodyOn: socket size: ( self receiveFrameSizeOn: socket ) ) ]
					on: Error
					do: [ :e | nil ].
				( frameValue respondsTo: #code )
					ifTrue: [ refusal := frameValue ]
					ifFalse: [ attempt := attempt + 1 ] ].
			self assert: refusal notNil description: 'duplicate hello must be refused with a decodable frame'.
			self assert: refusal code = 'Protocol' description: 'the refusal must be a named protocol failure'.
			self assert: ( refusal message asString includesSubstring: 'Duplicate hello' ) description: 'the refusal must name the protocol error'
		] ensure: [ socket destroy ] ]
]

{ #category : 'as yet unclassified' }
PRCHandshakeTest >> testResultMessageBeforeHelloIsRejected [
	"An application frame before hello is a handshake violation. The server still
	 announces itself (hello is written before it reads), so the stream is its
	 hello plus a refusal naming the violation, then a clean hangup."

	| bootstrap socket late refusal |
	bootstrap := PRCMessagePackCodec new.
	self withTestServerDo: [
		socket := self connectToTestServer.
		[
			late := Dictionary newFrom: {
				  ( 't' -> 1 ).
				  ( 'id' -> 'late-one' ).
				  ( 'ok' -> true ).
				  ( 'result' -> 42 ) }.
			self sendFrameOn: socket bytes: ( bootstrap encode: late ).
			self receiveFrameBodyOn: socket size: ( self receiveFrameSizeOn: socket ).
			refusal := bootstrap decode: ( self receiveFrameBodyOn: socket size: ( self receiveFrameSizeOn: socket ) ).
			self assert: ( refusal respondsTo: #code ) description: 'the refusal must arrive as a failure envelope'.
			self assert: refusal code = 'Protocol' description: 'early application frame must be refused with a named protocol failure'.
			self assert: ( refusal message asString includesSubstring: 'expected hello' ) description: 'the refusal must say the session never announced itself'
		] ensure: [ socket destroy ] ]
]

{ #category : 'as yet unclassified' }
PRCHandshakeTest >> withTestServerDo: aBlock [
	"Start a real RPC server on the scratch port, run the test block, and always
	 stop the server. The handshake tests speak raw TCP so they can inspect the
	 refusal frames an application session would never surface to its caller."

	| server |
	server := PRCServer new.
	server startOnPort: 19999.
	[ aBlock value ] ensure: [ server stop ]
]
