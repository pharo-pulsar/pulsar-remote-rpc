"One bounded, session-owned pause at a live exception context."
Class {
	#name : #PRCDebugStop,
	#superclass : #Object,
	#instVars : [ 'identifier', 'session', 'context', 'wake', 'lock', 'active' ],
	#category : #'PulsarRemoteRPC-Debug',
	#package : #PulsarRemoteRPC
}

{ #category : #'instance creation' }
PRCDebugStop class >> identifier: aString session: aSession context: aContext [
	^ self new initializeIdentifier: aString session: aSession context: aContext
]

{ #category : #initialization }
PRCDebugStop >> initializeIdentifier: aString session: aSession context: aContext [
	identifier := aString.
	session := aSession.
	context := aContext.
	wake := Semaphore new.
	lock := Mutex new.
	active := true.
	^ self
]

{ #category : #accessing }
PRCDebugStop >> identifier [ ^ identifier ]

{ #category : #accessing }
PRCDebugStop >> session [ ^ session ]

{ #category : #accessing }
PRCDebugStop >> context [ ^ context ]

{ #category : #lifecycle }
PRCDebugStop >> release [
	^ lock critical: [
		active ifFalse: [ false ] ifTrue: [
			active := false.
			wake signal.
			true ] ]
]

{ #category : #lifecycle }
PRCDebugStop >> waitForMilliseconds: milliseconds [
	^ wake waitTimeoutMilliseconds: milliseconds
]
