"
A structured error response from the other image. code preserves the wire error category, while messageText explains this occurrence. For example, a full handler queue signals an error whose code is 'Overloaded':

    [ remote call: 'slowOperation' with: nil timeoutMilliseconds: 3000 ]
        on: PRCRemoteError do: [ :error | error code ].

The failing handler's exception is kept in a bounded tail (most recent failures) on the image that answered, and failureId/failureOwner locate it there. remoteError answers the real exception, fetching it across the wire the first time it is needed and only then exporting it, like any object result. remoteContext answers the signaler stack that was frozen where the failure was raised: a remote proxy into the owning image's copied context chain, walkable with sender/receiver messages, or the live copied context when the failure belongs to this image. A failure that chained through nested RPCs still points at the original exception: when that lives in this image, remoteError and remoteContext are the actual local objects. remoteError answers nil when the failure was evicted, expired, or has no application exception behind it (Overloaded, decoding, timeouts).

Local timeouts and disconnects still signal ordinary local errors.

A request sent with call:with:timeoutMilliseconds:hold: parks the answering image's failed handler inside its failure handler for up to the hold time instead of unwinding: isHeld answers true while it is parked, remoteError/remoteContext resolve as usual, and resume wakes the handler so its pending ensure: blocks finally run. The peer may also subscribe to the Failure.held notification to learn about the park as it happens.
"
Class {
	#name : 'PRCRemoteError',
	#superclass : 'Error',
	#instVars : [
		'code',
		'failureId',
		'failureOwner',
		'connection',
		'remoteError',
		'remoteContext',
		'remoteResolved',
		'remoteHeld',
		'remoteSession'
	],
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'instance creation' }
PRCRemoteError class >> code: aString message: aMessage [

	^ self new
		  code: aString;
		  messageText: aMessage;
		  yourself
]

{ #category : 'instance creation' }
PRCRemoteError class >> code: aString message: aMessage failureId: anId owner: anEndpointId connection: aConnection [

	^ self new
		  code: aString;
		  messageText: aMessage;
		  failureId: anId;
		  failureOwner: anEndpointId;
		  connection: aConnection;
		  yourself
]

{ #category : 'instance creation' }
PRCRemoteError class >> fromFailureMessage: aFailureMessage connection: aConnection [
	"Build the client-side error for a failure answer. The self-contained wire
	 message must read consistently, so prefix it with the code unless it
	 already does; the locator lets remoteError resolve the real exception
	 later."

	| code explanation |
	code := aFailureMessage code ifNil: [ 'RemoteError' ].
	explanation := aFailureMessage message ifNil: [ 'Unknown error' ].
	^ self
		code: code
		message: ((explanation beginsWith: code , ': ')
			          ifTrue: [ explanation ]
			          ifFalse: [ code , ': ' , explanation ])
		failureId: aFailureMessage failureId
		owner: aFailureMessage failureOwner
		connection: aConnection

]

{ #category : 'instance creation' }
PRCRemoteError class >> localCode: aString message: aMessage [
	"Build the failure this image raises for a call it aborted itself: a cancel, a
	 closed session, a send that never reached the peer. It carries no failure
	 locator, so remoteError, remoteContext and isHeld stay empty and only code and
	 messageText are informative. The text follows the answer convention and is
	 prefixed with its code, so a log line reads alike whichever side aborted."

	^ self code: aString message: aString , ': ' , aMessage
]

{ #category : 'accessing' }
PRCRemoteError >> code [
	^ code
]

{ #category : 'accessing' }
PRCRemoteError >> code: aString [
	code := aString
]

{ #category : 'accessing' }
PRCRemoteError >> connection [

	^ connection
]

{ #category : 'accessing' }
PRCRemoteError >> connection: aConnection [

	connection := aConnection
]

{ #category : 'accessing' }
PRCRemoteError >> debugSession [
	"Answer the live remote session when the failure started one; otherwise
	 answer the held-failure facade when a locator is available."
	remoteSession ifNotNil: [ :session | ^ session ].
	failureId ifNil: [ ^ nil ].
	^ PRCHeldDebugSession on: self
]

{ #category : 'rivate\'' }
PRCRemoteError >> ensureRemoteInformationResolved [  
	"Resolve the failure locator once. A failure raised in this image (a
	nested call answered it back along the chain) resolves locally. Otherwise
	ask the owning image through Object.error, which exports the exception and
	its frozen signaler stack only now."

	remoteResolved == true ifTrue: [ ^ self ].
	(failureId notNil and: [ connection notNil ]) ifTrue: [
		failureOwner = connection localEndpointId
			ifTrue: [
				remoteError := connection failureAt: failureId.
				remoteContext := connection failureContextAt: failureId.
				remoteHeld := connection isHoldingFailure: failureId ]
			ifFalse: [
				| information |
				information := [
					connection call: 'Object.error'
						with: (Dictionary newFrom: { ('id' -> failureId) })
						timeoutMilliseconds: 3000 ]
					on: Error
					do: [ :ignored | nil ].
				(information isKindOf: Dictionary)
					ifTrue: [
						remoteError := connection objectFor: (information at: 'exception' ifAbsent: [ nil ]).
						remoteContext := connection objectFor: (information at: 'context' ifAbsent: [ nil ]).
						remoteHeld := information at: 'held' ifAbsent: [ false ] ]
					ifFalse: [ remoteError := connection objectFor: information ] ] ].
	remoteResolved := true
]

{ #category : 'accessing' }
PRCRemoteError >> failureId [

	^ failureId
]

{ #category : 'accessing' }
PRCRemoteError >> failureId: anId [

	failureId := anId
]

{ #category : 'accessing' }
PRCRemoteError >> failureOwner [

	^ failureOwner
]

{ #category : 'accessing' }
PRCRemoteError >> failureOwner: anEndpointId [

	failureOwner := anEndpointId
]

{ #category : 'accessing' }
PRCRemoteError >> isHeld [
	"Answer whether the image that raised this failure is keeping the failed
	handler parked instead of unwound, so the live stack is inspectable. True
	only when the request asked to hold and the hold has not ended."

	self ensureRemoteInformationResolved.
	^ remoteHeld == true
]

{ #category : 'ccessing\'' }
PRCRemoteError >> remoteContext [  
	"Answer the frozen signaler stack captured where the failure was raised:
	a proxy when the failure lives in the peer image, the live copied context
	when it belongs to this image; nil when there is no locator, the entry was
	evicted, or no stack was kept."

	self ensureRemoteInformationResolved.
	^ remoteContext
]

{ #category : 'accessing' }
PRCRemoteError >> remoteDebugSession [
	^ remoteSession
]

{ #category : 'ccessing\'' }
PRCRemoteError >> remoteError [  
	"Answer the real exception behind this failure, fetching it from the image
	that raised it the first time it is needed; nil when there is no failure
	locator or the entry was evicted."

	self ensureRemoteInformationResolved.
	^ remoteError
]

{ #category : 'accessing' }
PRCRemoteError >> remoteError: anError [

	remoteError := anError
]

{ #category : 'accessing' }
PRCRemoteError >> remoteSession [
	^ remoteSession
]

{ #category : 'accessing' }
PRCRemoteError >> remoteSession: aSession [
	remoteSession := aSession
]

{ #category : 'accessing' }
PRCRemoteError >> resume [
	"Wake the parked handler that raised this failure so it resumes normal
	unwinding; this releases the hold, it is not a debugger step. Answers true
	when a parked handler was woken and false when nothing was parked (never
	held, already released, or already timed out)."

	self ensureRemoteInformationResolved.
	(failureId notNil and: [ connection notNil and: [ remoteHeld == true ] ]) ifFalse: [ ^ false ].
	^ [ connection call: 'Object.failureRelease' with: (Dictionary newFrom: { ('id' -> failureId) }) timeoutMilliseconds: 3000 ]
		on: Error
		do: [ :ignored | false ]
]
