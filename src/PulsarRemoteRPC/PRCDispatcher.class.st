"An explicit method registry; never evaluate incoming code or selectors."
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
