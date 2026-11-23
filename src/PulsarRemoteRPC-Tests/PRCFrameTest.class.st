"
Transport framing tests with short socket reads, length limits, and four-byte little-endian headers. Reference conversion belongs to PRCReferenceCodec, so these tests only cover the framing layer.
"
Class {
	#name : 'PRCFrameTest',
	#superclass : 'TestCase',
	#category : 'PulsarRemoteRPC-Tests',
	#package : 'PulsarRemoteRPC-Tests'
}

{ #category : 'tests' }
PRCFrameTest >> testLittleEndianHeaderAndShortReads [
	| socket frame |
	socket := PRCTestSocket new.
	frame := PRCFrame new.
	frame write: 'abc' to: socket.
	self assert: (socket contents copyFrom: 1 to: 4) equals: #[4 0 0 0].
	socket bytes: socket contents.
	self assert: (frame readFrom: socket) equals: 'abc'
]

{ #category : 'tests' }
PRCFrameTest >> testRejectsOversizedAndTruncatedFrame [
	| socket frame |
	socket := PRCTestSocket new.
	frame := PRCFrame new.
	socket bytes: #[1 0 16 0].
	self should: [ frame readFrom: socket ] raise: PRCFrameError.
	socket bytes: #[4 0 0 0 163 97].
	self should: [ frame readFrom: socket ] raise: Error
]
