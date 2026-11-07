"
In-memory socket double that can deliberately return short reads. PRCFrameTest uses it to check that the frame reader requests the remaining bytes until it has a whole payload.
"
Class {
	#name : 'PRCTestSocket',
	#superclass : 'Object',
	#instVars : [
		'stream',
		'data',
		'position',
		'maxRead'
	],
	#category : 'PulsarRemoteRPC-Tests',
	#package : 'PulsarRemoteRPC-Tests'
}

{ #category : 'accessing' }
PRCTestSocket >> bytes: bytes [
	data := bytes.
	position := 1
]

{ #category : 'accessing' }
PRCTestSocket >> contents [
	^ stream contents
]

{ #category : 'initialization' }
PRCTestSocket >> initialize [
	super initialize.
	stream := ByteArray new writeStream.
	position := 1.
	maxRead := 2
]

{ #category : 'receiving' }
PRCTestSocket >> receiveDataInto: buffer startingAt: offset [
	| count |
	position > data size ifTrue: [ ^ 0 ].
	count := (maxRead min: (data size - position + 1)) min: (buffer size - offset + 1).
	1 to: count do: [ :index |
		buffer at: offset + index - 1 put: (data at: position + index - 1) ].
	position := position + count.
	^ count
]

{ #category : 'sending' }
PRCTestSocket >> sendData: bytes [
	stream nextPutAll: bytes.
	^ bytes size
]
