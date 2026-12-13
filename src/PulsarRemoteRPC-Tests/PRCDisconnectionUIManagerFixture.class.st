"
Records UI-manager debug submissions and expected-disconnection logging for isolated lifecycle tests.
"
Class {
	#name : 'PRCDisconnectionUIManagerFixture',
	#superclass : 'PulsarUIManager',
	#instVars : [
		'submitted',
		'logged'
	],
	#category : 'PulsarRemoteRPC-Tests',
	#package : 'PulsarRemoteRPC-Tests'
}

{ #category : 'error handling' }
PRCDisconnectionUIManagerFixture >> logExpectedDisconnection: anError [

	self logged add: anError
]

{ #category : 'accessing' }
PRCDisconnectionUIManagerFixture >> logged [

	^ logged ifNil: [ logged := OrderedCollection new ]
]

{ #category : 'error handling' }
PRCDisconnectionUIManagerFixture >> submitDebugRequestFor: anError [

	self submitted add: anError
]

{ #category : 'accessing' }
PRCDisconnectionUIManagerFixture >> submitted [

	^ submitted ifNil: [ submitted := OrderedCollection new ]
]
