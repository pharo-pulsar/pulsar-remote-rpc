"
A debugger-facing handle on a debug session running in a remote Pharo image.

It plays the role a debug client model plays for a debugger UI: the object the debugger talks to when the developer steps, restarts, forces a return, or proceeds a suspended context. The difference is that nothing actually runs in this image. Every action is forwarded through the wrapped session to the peer image where the failing process is parked, and the model reads its state back from that session.

This keeps the debugger side deliberately thin. It holds no stack of its own, never mirrors the suspended process, and does not subscribe to local process announcements. Whether the interrupted context looks dead, and whether it can be stepped, are both answered from the session: it is steppable only while the session is live and the peer has negotiated stepping support. A remote session is always a live one rather than a post-mortem snapshot, and the peer already trims the stack at the request boundary, so the model passes stack collections straight through.

Build it from a remote session with `on:`:

```smalltalk
debugger := PRCDebuggerClientModel on: aRemoteSession.
debugger stepOver: aContext.
```

See `StDebuggerClientModel` for the local-process equivalent this mirrors, `PRCRemoteDebugSession` for the client-side session handle it drives, and `PRCDebugSession` for the peer-side session that owns the suspended process.
"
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

	^ self session 
		returnExpression: aString 
		from: aContext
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
