"
A stand-in PRCConnection for the announcement services under test.

A change service only ever asks a session two things: be told this payload (notify:with:) and remember what to do when the session goes away (addOnClose:). So this stub records what it is told, can play back the close callbacks like a session that disconnected, and can fail on purpose the way a session that is already closing does.
"
Class {
	#name : 'PRCChangeSessionStub',
	#superclass : 'Object',
	#instVars : [
		'notifications',
		'closeCallbacks',
		'raiseOnNotify'
	],
	#category : 'PulsarRemoteRPC-Tests',
	#package : 'PulsarRemoteRPC-Tests'
}

{ #category : 'notification' }
PRCChangeSessionStub >> addOnClose: aBlock [

	closeCallbacks add: aBlock
]

{ #category : 'notification' }
PRCChangeSessionStub >> close [
	"Act like a session whose socket went away."

	closeCallbacks do: [ :each | each value ]
]

{ #category : 'initialization' }
PRCChangeSessionStub >> initialize [

	super initialize.
	notifications := OrderedCollection new.
	closeCallbacks := OrderedCollection new.
	raiseOnNotify := false
]

{ #category : 'accessing' }
PRCChangeSessionStub >> notificationNames [

	^ notifications collect: [ :each | each key ]
]

{ #category : 'accessing' }
PRCChangeSessionStub >> notificationPayloads [

	^ notifications collect: [ :each | each value ]
]

{ #category : 'accessing' }
PRCChangeSessionStub >> notifications [

	^ notifications asArray
]

{ #category : 'notification' }
PRCChangeSessionStub >> notify: aName with: aPayload [
	"Record what this peer asked me to run. raiseOnNotify makes me fail the way a
	 session that is already closing does, which is how a test checks that a service
	 stops trying to talk to it."

	raiseOnNotify ifTrue: [ self error: 'This stub session cannot be told anything' ].
	notifications add: aName -> aPayload
]

{ #category : 'notification' }
PRCChangeSessionStub >> raiseOnNotify: aBoolean [

	raiseOnNotify := aBoolean
]
