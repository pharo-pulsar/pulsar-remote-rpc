"
An inspection handle for one failure that crossed the RPC wire, anchored to the PRCRemoteError and the failure locator (a failure ID plus owning endpoint) it carries. The image that answered a failed request keeps a bounded tail of its recent failures; through this session you reach into that record: the real exception behind the failure, fetched from the owning image and exported only on first use; the signaler context chain frozen where the failure was raised — a remote proxy when the failure lives in the peer, the live local context when a nested RPC chain traced back to an exception raised here; and a bounded, deepest-first walk of frame descriptors assembled one remote hop at a time, tolerating frames that cannot be read.

Failures requested with a hold park the answering image's failed handler without unwinding it, so its live stack stays inspectable. The session reports whether such a hold is still active and can wake the parked handler, releasing the hold so the handler's ensure: blocks finally run; waking is not debugger stepping, and there is no stepping or continuing past the failing send. A session also materializes on its own when the peer announces a Failure.held notification, which only failures the peer raised itself produce. Failures that carry no locator — timeouts, overload rejections, decoding errors — answer no session at all.

```smalltalk
""Client image: a hold-aware call parks the peer's failed handler""
[ remote call: 'boom' with: nil timeoutMilliseconds: 3000 hold: 30000 ]
    on: PRCRemoteError do: [ :error |
        | session |
        session := error debugSession.
        session stack.      ""=> frame descriptors, deepest first""
        session isHeld.     ""=> true while the handler is parked""
        session resume ]    ""=> true: wakes it and releases the hold""
```

Sessions come from `PRCRemoteError>>#debugSession` or are built from the peer's held notification; see `PRCRemoteError` for the failure model and `PRCConnection` for hold-aware calls and `Failure.held` subscriptions. Despite the similar name, PRCDebugService is a separate feature: it inspects a stopped SUnit test, not a failed RPC handler.
"
Class {
	#name : 'PRCHeldDebugSession',
	#superclass : 'Object',
	#instVars : [
		'error'
	],
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'instance creation' }
PRCHeldDebugSession class >> forHeldNotification: parameters connection: aConnection [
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
PRCHeldDebugSession class >> on: aPRCRemoteError [

	^ self new
		error: aPRCRemoteError;
		yourself
]

{ #category : 'accessing' }
PRCHeldDebugSession >> error [

	^ error
]

{ #category : 'accessing' }
PRCHeldDebugSession >> error: aPRCRemoteError [

	error := aPRCRemoteError
]

{ #category : 'accessing' }
PRCHeldDebugSession >> failureId [

	^ error failureId
]

{ #category : 'controlling' }
PRCHeldDebugSession >> isHeld [

	^ error isHeld
]

{ #category : 'accessing' }
PRCHeldDebugSession >> maxStackFrames [
	"Frames reported by stack, deepest first. Matches the answering image's
	failure context depth limit; deeper frames were never kept."

	^ 64
]

{ #category : 'printing' }
PRCHeldDebugSession >> printOn: aStream [

	aStream
		nextPutAll: self class name;
		nextPutAll: ' (failureId=';
		nextPutAll: ( error failureId ifNil: [ 'nil' ] ifNotNil: [ :identifier | identifier asString ] );
		nextPutAll: ')'
]

{ #category : 'accessing' }
PRCHeldDebugSession >> remoteContext [

	^ error remoteContext
]

{ #category : 'accessing' }
PRCHeldDebugSession >> remoteError [

	^ error remoteError
]

{ #category : 'controlling' }
PRCHeldDebugSession >> resume [

	^ error resume
]

{ #category : 'accessing' }
PRCHeldDebugSession >> stack [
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
PRCHeldDebugSession >> valueSafely: aBlock [

	^ [ aBlock value ]
		on: Error
		do: [ :ignored | nil ]
]
