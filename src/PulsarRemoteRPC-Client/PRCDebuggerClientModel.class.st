Class {
	#name : 'PRCDebuggerClientModel',
	#superclass : 'Object',
	#instVars : [
		'session'
	],
	#category : 'PulsarRemoteRPC-Client',
	#package : 'PulsarRemoteRPC-Client'
}

{ #category : 'accessing' }
PRCDebuggerClientModel class >> on: aSession [
	^ self basicNew
		session: aSession;
		yourself
]

{ #category : 'accessing' }
PRCDebuggerClientModel >> filterStack: aCollection [
	"The peer already trims the stack at the request boundary."
	^ aCollection
]

{ #category : 'accessing' }
PRCDebuggerClientModel >> isContextSteppable [
	^ self session isLive and: [ self session supportsStepping ]
]

{ #category : 'accessing' }
PRCDebuggerClientModel >> isInterruptedContextDead [
	^ self session isLive not
]

{ #category : 'accessing' }
PRCDebuggerClientModel >> isInterruptedContextPostMortem [
	^ false
]

{ #category : 'accessing' }
PRCDebuggerClientModel >> proceedDebugSession [
	^ self session proceed
]

{ #category : 'accessing' }
PRCDebuggerClientModel >> restartContext: aContext [
	^ self session restart: aContext
]

{ #category : 'accessing' }
PRCDebuggerClientModel >> returnValueFromExpression: aString fromContext: aContext [
	^ self session returnExpression: aString from: aContext
]

{ #category : 'accessing' }
PRCDebuggerClientModel >> session [
	^ session
]

{ #category : 'accessing' }
PRCDebuggerClientModel >> session: aSession [
	session := aSession
]

{ #category : 'accessing' }
PRCDebuggerClientModel >> stepInto: aContext [
	^ self session stepInto: aContext
]

{ #category : 'accessing' }
PRCDebuggerClientModel >> stepOver: aContext [
	^ self session stepOver: aContext
]

{ #category : 'accessing' }
PRCDebuggerClientModel >> stepThrough: aContext [
	^ self session stepThrough: aContext
]
