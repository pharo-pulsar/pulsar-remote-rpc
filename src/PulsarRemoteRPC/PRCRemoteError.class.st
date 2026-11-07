"
A structured error response from the other image. code preserves the wire error category, while messageText explains this occurrence. For example, a full handler queue signals an error whose code is 'Overloaded':

    [ remote call: 'slowOperation' with: nil timeoutMilliseconds: 3000 ]
        on: PRCRemoteError do: [ :error | error code ].

Local timeouts and disconnects still signal ordinary local errors.
"
Class {
	#name : 'PRCRemoteError',
	#superclass : 'Error',
	#instVars : [
		'code',
		'failureInformation'
	],
	#category : 'PulsarRemoteRPC',
	#package : 'PulsarRemoteRPC'
}

{ #category : 'instance creation' }
PRCRemoteError class >> code: aString message: aMessage [
	^ self new code: aString; messageText: aMessage; yourself
]

{ #category : 'accessing' }
PRCRemoteError >> code [
	^ code
]

{ #category : 'accessing' }
PRCRemoteError >> code: aString [
	code := aString
]
