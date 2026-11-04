"Registry of RPC operation names and their target-side handlers. A handler runs in a separate process with decoded parameters; a session-aware handler also receives its PRCConnection. Object invocation is registered automatically by PRCConnection. Register optional operations on the server dispatcher:

    server dispatcher register: 'ping' do: [ :ignored | 'pong' ].

From the other image:
    remote call: 'ping' with: nil timeoutMilliseconds: 3000.

Registration is synchronized; dispatch copies the handler under the lock and runs it outside the lock, so nested calls and registration do not hold the registry lock."
Class {
	#name : #PRCDispatcher,
	#superclass : #Object,
	#instVars : [ 'handlers', 'lock' ],
	#category : #'PulsarRemoteRPC-Session',
	#package : #PulsarRemoteRPC
}

{ #category : #initialization }
PRCDispatcher >> initialize [
	super initialize.
	handlers := Dictionary new.
	lock := Mutex new
]

{ #category : #registration }
PRCDispatcher >> register: methodName do: aBlock [
	methodName isString ifFalse: [ self error: 'RPC method name must be a string' ].
	lock critical: [ handlers at: methodName put: [ :parameters :session | aBlock value: parameters ] ]
]

{ #category : #registration }
PRCDispatcher >> register: methodName withSessionDo: aBlock [
	methodName isString ifFalse: [ self error: 'RPC method name must be a string' ].
	lock critical: [ handlers at: methodName put: aBlock ]
]

{ #category : #dispatching }
PRCDispatcher >> dispatch: methodName with: parameters [
	^ self dispatch: methodName with: parameters in: nil
]

{ #category : #dispatching }
PRCDispatcher >> dispatch: methodName with: parameters in: aConnection [
	| block |
	block := lock critical: [ handlers at: methodName ifAbsent: [ nil ] ].
	block ifNil: [ self error: 'Unknown RPC method: ', methodName ].
	^ block value: parameters value: aConnection
]
