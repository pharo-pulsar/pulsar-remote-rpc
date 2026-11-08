"
One parked handler failure. When a request asks the answering image to hold,
the worker that answered the failure waits here instead of unwinding, so the
handler's live stack stays inspectable and its ensure: blocks have not run.
The peer ends the wait explicitly with Object.failureRelease; a timeout ends
it automatically. Because the hold is registered before the failure answer
reaches the peer, and the one-count semaphore keeps a signal that arrives
before the wait, release and release-before-wait can never be lost.

The hold belongs to PRCFailureHold's owning connection; the failureId is the
same locator PRCRemoteError carries.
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
