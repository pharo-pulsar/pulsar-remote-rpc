Class {
	#name : 'PRCDebugSessionService',
	#superclass : 'Object',
	#category : 'PulsarRemoteRPC-Server',
	#package : 'PulsarRemoteRPC-Server'
}

{ #category : 'operations' }
PRCDebugSessionService class >> frame: parameters in: session [
	| pair |
	pair := self frameIdFrom: parameters in: session.
	^ (pair first) frameValuesAt: (pair second) in: session
]

{ #category : 'private' }
PRCDebugSessionService class >> frameIdFrom: parameters in: session [
	| handle frameId |
	handle := self handleFrom: parameters in: session.
	frameId := parameters at: 'frameId' ifAbsent: [ nil ].
	(frameId isInteger and: [ frameId > 0 ])
		ifFalse: [ PRCInvalidParametersError signal: 'Invalid debug frame identifier' ].
	^ Array with: handle with: frameId
]

{ #category : 'private' }
PRCDebugSessionService class >> handleFrom: parameters in: session [
	| identifier handle |
	(parameters isKindOf: Dictionary)
		ifFalse: [ PRCInvalidParametersError signal: 'Expected debug session parameters' ].
	identifier := parameters at: 'sessionId' ifAbsent: [ nil ].
	(identifier isString and: [ identifier isEmpty not ])
		ifFalse: [ PRCInvalidParametersError signal: 'Expected a debug session ID string' ].
	handle := session debugSessionAt: identifier.
	handle ifNil: [ PRCDebugError signal: 'Unknown or expired debug session' ].
	^ handle
]

{ #category : 'operations' }
PRCDebugSessionService class >> installOn: aDispatcher [
	aDispatcher
		register: 'Debug.sessionStatus' withSessionDo: [ :parameters :session |
			self status: parameters in: session ];
		register: 'Debug.sessionStack' withSessionDo: [ :parameters :session |
			self stack: parameters in: session ];
		register: 'Debug.sessionFrame' withSessionDo: [ :parameters :session |
			self frame: parameters in: session ];
		register: 'Debug.sessionProceed' withSessionDo: [ :parameters :session |
			self proceed: parameters in: session ];
		register: 'Debug.sessionTerminate' withSessionDo: [ :parameters :session |
			self terminate: parameters in: session ];
		register: 'Debug.sessionStepOver' withSessionDo: [ :parameters :session |
			self step: #stepOver: parameters: parameters in: session ];
		register: 'Debug.sessionStepInto' withSessionDo: [ :parameters :session |
			self step: #stepInto: parameters: parameters in: session ];
		register: 'Debug.sessionStepThrough' withSessionDo: [ :parameters :session |
			self step: #stepThrough: parameters: parameters in: session ];
		register: 'Debug.sessionRestart' withSessionDo: [ :parameters :session |
			self step: #restartFrame: parameters: parameters in: session ];
		register: 'Debug.sessionReturn' withSessionDo: [ :parameters :session |
			self return: parameters in: session ].
	^ self
]

{ #category : 'operations' }
PRCDebugSessionService class >> proceed: parameters in: session [
	^ (self handleFrom: parameters in: session) proceed
]

{ #category : 'operations' }
PRCDebugSessionService class >> return: parameters in: session [
	| pair expression |
	pair := self frameIdFrom: parameters in: session.
	expression := parameters at: 'expression' ifAbsent: [ nil ].
	(expression isString and: [ expression isEmpty not ])
		ifFalse: [ PRCInvalidParametersError signal: 'Expected a return value expression' ].
	^ (pair first) returnExpression: expression frame: (pair second)
]

{ #category : 'Protocol (operations) - 7 selector(s)' }
PRCDebugSessionService class >> stack: parameters in: session [
	| handle start count |
	handle := self handleFrom: parameters in: session.
	start := parameters at: 'start' ifAbsent: [ 1 ].
	count := parameters at: 'count' ifAbsent: [ 32 ].
	((start isInteger and: [ start between: 1 and: PRCDebugService maxStackFrames + 1 ])
		and: [ count isInteger and: [ count > 0 ] ])
		ifFalse: [ PRCInvalidParametersError signal: 'Invalid debug stack page range' ].
	^ handle stackPageFrom: start count: (count min: PRCDebugService maxStackPageItems)
]

{ #category : 'operations' }
PRCDebugSessionService class >> status: parameters in: session [
	| identifier |

	(parameters isKindOf: Dictionary)
		ifFalse: [ PRCInvalidParametersError signal: 'Expected debug session parameters' ].
	identifier := parameters at: 'sessionId' ifAbsent: [ nil ].
	(identifier isString and: [ identifier isEmpty not ])
		ifFalse: [ PRCInvalidParametersError signal: 'Expected a debug session ID string' ].
	^ (session debugSessionAt: identifier) notNil
]

{ #category : 'operations' }
PRCDebugSessionService class >> step: aSelector parameters: parameters in: session [
	| pair |
	pair := self frameIdFrom: parameters in: session.
	^ (pair first) perform: aSelector with: (pair second)
]

{ #category : 'operations' }
PRCDebugSessionService class >> terminate: parameters in: session [
	^ (self handleFrom: parameters in: session) terminate
]
