"
Tests safe classification, logging and debugger suppression for expected RPC lifecycle failures while preserving ordinary and genuine remote errors.
"
Class {
	#name : 'PRCExpectedDisconnectionTest',
	#superclass : 'TestCase',
	#category : 'PulsarRemoteRPC-Tests',
	#package : 'PulsarRemoteRPC-Tests'
}

{ #category : 'tests' }
PRCExpectedDisconnectionTest >> testAutomaticErrorHandlerSelectionUsesProductionHandler [

	self assert: ErrorHandler forCurrentSystemConfiguration class equals: PulsarErrorHandler
]

{ #category : 'tests' }
PRCExpectedDisconnectionTest >> testErrorHandlerFixtureIsNotEligibleForAutomaticSelection [

	self deny: PRCDisconnectionErrorHandlerFixture isValidForCurrentSystemConfiguration
]

{ #category : 'tests' }
PRCExpectedDisconnectionTest >> testExpectedLifecycleClassification [

	{ PRCConnectionClosed new. PRCDebugSessionNotLive new.
		PRCReferenceExpired new. PRCLocalConnectionClosed localCode: 'ConnectionClosed' message: 'closed' }
		do: [ :each | self assert: (PulsarErrorHandler isExpectedDisconnection: each) ].
	self deny: (PulsarErrorHandler isExpectedDisconnection: Error new).
	self deny: (PulsarErrorHandler isExpectedDisconnection:
		(PRCRemoteError code: 'ConnectionClosed' message: 'peer failure'))
]

{ #category : 'tests' }
PRCExpectedDisconnectionTest >> testExpectedLoggingDoesNotTraverseTheSignalerContext [
	| error |

	error := [ PRCConnectionClosed signal: 'Expected lifecycle logging check' ]
		on: PRCConnectionClosed do: [ :e | e ].
	self shouldnt: [ PulsarErrorHandler logExpectedDisconnection: error ] raise: Error
]

{ #category : 'tests' }
PRCExpectedDisconnectionTest >> testHandlerStillSubmitsOrdinaryAndRemoteErrors [

	{ Error new. PRCRemoteError code: 'HandlerError' message: 'peer'.
		PRCRemoteError code: 'ConnectionClosed' message: 'genuine peer error' } do: [ :unsignaled |
		| handler error |
		error := [ unsignaled signal ] on: Error do: [ :e | e ].
		handler := PRCDisconnectionErrorHandlerFixture new.
		handler handleError: error log: false.
		self assert: handler submitted asArray equals: { error } ]
]

{ #category : 'tests' }
PRCExpectedDisconnectionTest >> testHandlerSuppressesLifecycleFailuresWithAndWithoutLogging [

	{ PRCConnectionClosed new. PRCDebugSessionNotLive new.
		PRCReferenceExpired new. PRCLocalConnectionClosed new } do: [ :unsignaled |
		| handler error |
		error := [ unsignaled signal ] on: Error do: [ :e | e ].
		handler := PRCDisconnectionErrorHandlerFixture new.
		handler handleError: error log: false.
		self assert: handler submitted isEmpty.
		self assert: handler logged isEmpty.
		handler handleError: error log: true.
		self assert: handler submitted isEmpty.
		self assert: handler logged asArray equals: { error } ]
]

{ #category : 'tests' }
PRCExpectedDisconnectionTest >> testUIManagerStillSubmitsOrdinaryAndRemoteErrors [

	{ Error. PRCRemoteError } do: [ :errorClass |
		| manager error |
		manager := PRCDisconnectionUIManagerFixture new.
		error := [ errorClass signal: 'Expected test logging' ] on: Error do: [ :e | e ].
		manager handleError: error.
		self assert: manager submitted asArray equals: { error } ]
]

{ #category : 'tests' }
PRCExpectedDisconnectionTest >> testUIManagerSuppressesLifecycleFailures [

	{ PRCConnectionClosed new. PRCDebugSessionNotLive new.
		PRCReferenceExpired new. PRCLocalConnectionClosed new } do: [ :error |
		| manager |
		manager := PRCDisconnectionUIManagerFixture new.
		manager handleError: error.
		self assert: manager submitted isEmpty.
		self assert: manager logged asArray equals: { error } ]
]

{ #category : 'tests' }
PRCExpectedDisconnectionTest >> testUnclassifiedDebugTerminationCodeIsNotSuppressed [
	| failure handler manager |

	failure := [ (PRCRemoteError code: 'DebugTerminated' message: 'A peer error') signal ]
		on: PRCRemoteError do: [ :e | e ].
	self deny: (PulsarErrorHandler isExpectedDisconnection: failure).
	handler := PRCDisconnectionErrorHandlerFixture new.
	handler handleError: failure log: false.
	self assert: handler submitted asArray equals: { failure }.
	manager := PRCDisconnectionUIManagerFixture new.
	manager handleError: failure.
	self assert: manager submitted asArray equals: { failure }
]
