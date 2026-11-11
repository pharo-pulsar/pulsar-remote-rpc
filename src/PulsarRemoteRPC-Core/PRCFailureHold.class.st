"
One failed handler parked with its stack still live on the image that answered a request. When a caller asks for a hold, the worker that ran the failing handler waits here instead of unwinding: the handler's ensure: blocks have not run and its live stack stays inspectable from the peer. The connection registers the hold before the failure answer can leave and announces Failure.held to the peer, so inspecting and releasing can never race the reply.

The wait ends two ways: the peer releases it explicitly through Object.failureRelease, waking the handler so normal unwinding finally proceeds, or the hold times out. Only the first release wakes the worker, and a lost release is impossible — the semaphore counts a signal that arrives before the wait, and registration always precedes the answer. As the woken worker unwinds it removes the registry entry itself. Only failures this image raised itself can be parked: a failure that is already a relayed PRCRemoteError keeps its original locator, and its stack lives in the owning image.

```smalltalk
""Client image: the request parks the peer's failed handler""
[ remote call: 'boom' with: nil timeoutMilliseconds: 3000 hold: 30000 ]
    on: PRCRemoteError do: [ :error |
        error debugSession resume ]   ""=> Object.failureRelease wakes the hold here""

""Answering image: the failed worker is waiting inside the hold until resume or timeout""
```

Holds belong to the connection that parked them and carry the same failure ID that `PRCRemoteError` reports; the connection creates and resolves them internally, and callers meet them indirectly through `PRCRemoteError>>#isHeld` and `PRCRemoteError>>#resume`, or react to the park itself via `PRCConnection>>#onFailureHeld:`.
"
Class {
	#name : 'PRCFailureHold',
	#superclass : 'Object',
	#instVars : [
		'failureId',
		'wait',
		'lock',
		'released'
	],
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'instance creation' }
PRCFailureHold class >> failureId: anId [

	^ self new
		initializeFailureId: anId;
		yourself
]

{ #category : 'accessing' }
PRCFailureHold >> failureId [

	^ failureId
]

{ #category : 'initialize-release' }
PRCFailureHold >> initializeFailureId: anId [

	failureId := anId.
	wait := Semaphore new.
	lock := Mutex new.
	released := false
]

{ #category : 'controlling' }
PRCFailureHold >> release [
	"Wake the parked worker. Answer true only for the first release."

	^ lock critical: [
		released ifTrue: [ false ] ifFalse: [
			released := true.
			wait signal.
			true ] ]
]

{ #category : 'controlling' }
PRCFailureHold >> waitTimeoutMilliseconds: milliseconds [
	"Answer true when the peer released this hold before the deadline."

	^ [ wait waitTimeoutMilliseconds: milliseconds ]
		on: Error
		do: [ :ignored | false ]
]
