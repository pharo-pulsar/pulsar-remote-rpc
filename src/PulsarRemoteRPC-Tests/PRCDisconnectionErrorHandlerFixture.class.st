"
Records error-handler submissions and logging without opening a debugger. Used to verify expected RPC lifecycle failures.
"
Class {
	#name : 'PRCDisconnectionErrorHandlerFixture',
	#superclass : 'PulsarErrorHandler',
	#instVars : [
		'submitted',
		'logged'
	],
	#category : 'PulsarRemoteRPC-Tests',
	#package : 'PulsarRemoteRPC-Tests'
}

{ #category : 'testing' }
PRCDisconnectionErrorHandlerFixture class >> isValidForCurrentSystemConfiguration [

	^ false
]

{ #category : 'error handling' }
PRCDisconnectionErrorHandlerFixture >> logError: anError [

	self logged add: anError
]

{ #category : 'error handling' }
PRCDisconnectionErrorHandlerFixture >> logExpectedDisconnection: anError [

	self logged add: anError
]

{ #category : 'accessing' }
PRCDisconnectionErrorHandlerFixture >> logged [

	^ logged ifNil: [ logged := OrderedCollection new ]
]

{ #category : 'error handling' }
PRCDisconnectionErrorHandlerFixture >> submitDebugRequestFor: anError [

	self submitted add: anError
]

{ #category : 'accessing' }
PRCDisconnectionErrorHandlerFixture >> submitted [

	^ submitted ifNil: [ submitted := OrderedCollection new ]
]
