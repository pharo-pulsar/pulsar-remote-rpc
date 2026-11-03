"An in-memory socket double that deliberately returns short reads."
Class {
	#name : #PRCTestSocket,
	#superclass : #Object,
	#instVars : [ 'stream', 'data', 'position', 'maxRead' ],
	#category : #'PulsarRemoteRPC-Tests',
	#package : #'PulsarRemoteRPC-Tests'
}

{ #category : #initialization }
PRCTestSocket >> initialize [
	super initialize.
	stream := ByteArray new writeStream.
	position := 1.
	maxRead := 2
]

{ #category : #accessing }
PRCTestSocket >> contents [
	^ stream contents
]

{ #category : #accessing }
PRCTestSocket >> bytes: bytes [
	data := bytes.
	position := 1
]

{ #category : #sending }
PRCTestSocket >> sendData: bytes [
	stream nextPutAll: bytes.
	^ bytes size
]

{ #category : #receiving }
PRCTestSocket >> receiveDataInto: buffer startingAt: offset [
	| count |
	position > data size ifTrue: [ ^ 0 ].
	count := (maxRead min: (data size - position + 1)) min: (buffer size - offset + 1).
	1 to: count do: [ :index |
		buffer at: offset + index - 1 put: (data at: position + index - 1) ].
	position := position + count.
	^ count
]
