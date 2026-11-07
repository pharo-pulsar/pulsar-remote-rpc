"
Registry of RPC operation names and their target-side handlers. A handler runs in a separate process with decoded parameters; a session-aware handler also receives its PRCConnection. Object invocation is registered automatically by PRCConnection. Register optional operations on the server dispatcher:

    server dispatcher register: 'ping' do: [ :ignored | 'pong' ].

From the other image:
    remote call: 'ping' with: nil timeoutMilliseconds: 3000.

Registration is synchronized; dispatch copies the handler under the lock and runs it outside the lock, so nested calls and registration do not hold the registry lock.
"
Class {
	#name : 'PRCDispatcher',
	#superclass : 'Object',
	#instVars : [
		'handlers',
		'lock'
	],
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'dispatching' }
PRCDispatcher >> dispatch: methodName with: parameters [
	"Invoke a registered handler locally, without a connection. Suitable for
	 handlers registered with register:do: and local tests. A session-aware
	 handler receives nil as its second argument. For an actual remote request,
	 send PRCConnection>>call:with:timeoutMilliseconds: instead."
	^ self dispatch: methodName with: parameters in: nil
]

{ #category : 'dispatching' }
PRCDispatcher >> dispatch: methodName with: parameters in: aConnection [
	"Find the local handler by RPC name, then pass decoded parameters and the
	 receiving connection. Unknown names signal an Error. Lookup is synchronized,
	 but handler execution occurs outside the lock to allow nested requests and
	 registration. PRCConnection calls this from a separate handler process."
	| block |
	block := lock critical: [ handlers at: methodName ifAbsent: [ nil ] ].
	block ifNil: [ self error: 'Unknown RPC method: ', methodName ].
	^ block value: parameters value: aConnection
]

{ #category : 'initialization' }
PRCDispatcher >> initialize [
	super initialize.
	handlers := Dictionary new.
	lock := Mutex new
]

{ #category : 'registration' }
PRCDispatcher >> register: methodName do: aBlock [
	"Install a handler in this image for a named RPC operation. The block receives
	 one decoded argument and its answer is sent back to the caller. This registers
	 the operation; it does not call the other image. Registering the same name
	 again replaces the previous handler.

	 Target image:
	     server dispatcher register: 'ping' do: [ :ignored | 'pong' ].
	 Client image:
	     remote call: 'ping' with: nil timeoutMilliseconds: 3000.

	 Use register:withSessionDo: when the handler also needs the connection."
	methodName isString ifFalse: [ self error: 'RPC method name must be a string' ].
	lock critical: [ handlers at: methodName put: [ :parameters :session | aBlock value: parameters ] ]
]

{ #category : 'registration' }
PRCDispatcher >> register: methodName withSessionDo: aBlock [
	"Install a two-argument handler. The first argument is decoded request data;
	 the second is the PRCConnection on which this request arrived. Use it for
	 session-owned exports, notifications, or close callbacks.

	 Target image:
	     server dispatcher register: 'myRoot' withSessionDo: [ :ignored :session |
	         session export: Smalltalk globals ].
	 Client image:
	     descriptor := remote call: 'myRoot' with: nil timeoutMilliseconds: 3000.
	     globals := remote proxyFor: descriptor.

	 The handler runs outside the reader process, so it may call back into the
	 peer. Re-registering the same name replaces the previous handler."
	methodName isString ifFalse: [ self error: 'RPC method name must be a string' ].
	lock critical: [ handlers at: methodName put: aBlock ]
]
