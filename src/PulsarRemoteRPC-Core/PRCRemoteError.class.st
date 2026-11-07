"
A structured error response from the other image. code preserves the wire error category, while messageText explains this occurrence. For example, a full handler queue signals an error whose code is 'Overloaded':

    [ remote call: 'slowOperation' with: nil timeoutMilliseconds: 3000 ]
        on: PRCRemoteError do: [ :error | error code ].

The failing handler's exception is kept in a bounded tail (most recent failures) on the image that answered, and failureId/failureOwner locate it there. remoteError answers the real exception, fetching it across the wire the first time it is needed and only then exporting it, like any object result. A failure that chained through nested RPCs still points at the original exception: when that lives in this image, remoteError is the actual local object. remoteError answers nil when the failure was evicted, expired, or has no application exception behind it (Overloaded, decoding, timeouts).

Local timeouts and disconnects still signal ordinary local errors.
"
Class {
	#name : 'PRCRemoteError',
	#superclass : 'Error',
	#instVars : [
		'code',
		'failureId',
		'failureOwner',
		'connection',
		'remoteError'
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
PRCRemoteError >> remoteError [
	"Answer the real exception behind this failure, fetching it from the image
	that raised it the first time it is needed; nil when there is no failure
	locator or the entry was evicted."

	remoteError ifNotNil: [ ^ remoteError ].
	failureId ifNil: [ ^ nil ].
	remoteError := self resolveRemoteError.
	^ remoteError
]

{ #category : 'accessing' }
PRCRemoteError >> remoteError: anError [

	remoteError := anError
]

{ #category : 'private' }
PRCRemoteError >> resolveRemoteError [
	"A failure raised in this image (a nested call answered it back to the
	chain) resolves locally. Otherwise ask the owning image through
	Object.error, which exports the exception only now."

	connection ifNil: [ ^ nil ].
	failureOwner = connection localEndpointId ifTrue: [ ^ connection failureAt: failureId ].
	^ [
		  connection objectFor:
			  (connection call: 'Object.error' with: (Dictionary newFrom: { ('id' -> failureId) }) timeoutMilliseconds: 3000) ]
		  on: Error
		  do: [ :ignored | nil ]
]
