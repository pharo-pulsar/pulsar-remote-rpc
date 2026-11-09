Class {
	#name : 'PRCDebugSession',
	#superclass : 'Object',
	#instVars : [
		'error'
	],
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'instance creation' }
PRCDebugSession class >> forHeldNotification: parameters connection: aConnection [
	"Build the session for the peer's Failure.held notification. The failure
	belongs to the peer, so resolution goes through Object.error over this very
	connection; only failures the peer raised itself are notified."

	^ self on: (PRCRemoteError
		code: 'HandlerError'
		message: (parameters at: 'message' ifAbsent: [ '' ])
		failureId: (parameters at: 'failureId' ifAbsent: [ nil ])
		owner: aConnection remoteEndpointId
		connection: aConnection)
]

{ #category : 'instance creation' }
PRCDebugSession class >> on: aPRCRemoteError [

	^ self new
		error: aPRCRemoteError;
		yourself
]

{ #category : 'accessing' }
PRCDebugSession >> error [

	^ error
]

{ #category : 'accessing' }
PRCDebugSession >> error: aPRCRemoteError [

	error := aPRCRemoteError
]

{ #category : 'accessing' }
PRCDebugSession >> failureId [

	^ error failureId
]

{ #category : 'controlling' }
PRCDebugSession >> isHeld [

	^ error isHeld
]

{ #category : 'accessing' }
PRCDebugSession >> maxStackFrames [
	"Frames reported by stack, deepest first. Matches the answering image's
	failure context depth limit; deeper frames were never kept."

	^ 64
]

{ #category : 'printing' }
PRCDebugSession >> printOn: aStream [

	aStream
		nextPutAll: self class name;
		nextPutAll: ' (failureId=';
		nextPutAll: ( error failureId ifNil: [ 'nil' ] ifNotNil: [ :identifier | identifier asString ] );
		nextPutAll: ')'
]

{ #category : 'accessing' }
PRCDebugSession >> remoteContext [

	^ error remoteContext
]

{ #category : 'accessing' }
PRCDebugSession >> remoteError [

	^ error remoteError
]

{ #category : 'controlling' }
PRCDebugSession >> resume [

	^ error resume
]

{ #category : 'accessing' }
PRCDebugSession >> stack [
	"Answer one Dictionary per frame of the frozen failure stack, deepest
	first: index, class and selector names. Each hop is a remote message to
	the owning image, bounded by maxStackFrames; a frame that cannot be read
	answers nil fields instead of failing the walk."

	| context frames index |
	context := self remoteContext.
	frames := OrderedCollection new.
	index := 1.
	[ context notNil and: [ frames size < self maxStackFrames ] ] whileTrue: [
		frames add: (Dictionary newFrom: {
				('index' -> index).
				('class' -> (self valueSafely: [ context class name ])).
				('selector' -> (self valueSafely: [ context selector asString ])) }).
		index := index + 1.
		context := self valueSafely: [ context sender ] ].
	^ frames
]

{ #category : 'private' }
PRCDebugSession >> valueSafely: aBlock [

	^ [ aBlock value ]
		on: Error
		do: [ :ignored | nil ]
]
