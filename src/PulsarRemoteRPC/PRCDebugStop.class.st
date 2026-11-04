"One target-side pause holding a live failure context and the owning session. The SUnit worker waits on a semaphore for an explicit release or bounded timeout. Only PRCDebugService should expose stack inspection: it checks session ownership and removes the stop before release. Disconnect releases all stops belonging to its session."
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
