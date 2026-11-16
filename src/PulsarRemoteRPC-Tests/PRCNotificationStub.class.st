"
A stand-in session for the inbound side of a change notification.

A dispatcher hands a notification to the connection it arrived on, so what a test needs to know is which object was told. I record the payloads I was given instead of invalidating caches, and a test that the wrong object was told fails because I stay empty.
"
Class {
	#name : 'PRCNotificationStub',
	#superclass : 'Object',
	#instVars : [
		'classChanges',
		'methodChanges'
	],
	#category : 'PulsarRemoteRPC-Tests',
	#package : 'PulsarRemoteRPC-Tests'
}

{ #category : 'accessing' }
PRCNotificationStub >> classChanges [

	^ classChanges asArray
]

{ #category : 'initialization' }
PRCNotificationStub >> initialize [

	super initialize.
	classChanges := OrderedCollection new.
	methodChanges := OrderedCollection new
]

{ #category : 'accessing' }
PRCNotificationStub >> methodChanges [

	^ methodChanges asArray
]

{ #category : 'notification' }
PRCNotificationStub >> remoteClassChanged: payload [
	"A peer told me about a class. A real session would drop the cached catalog entry
	 for it; I only remember that I was the one asked."

	classChanges add: payload
]

{ #category : 'notification' }
PRCNotificationStub >> remoteMethodChanged: payload [

	methodChanges add: payload
]
