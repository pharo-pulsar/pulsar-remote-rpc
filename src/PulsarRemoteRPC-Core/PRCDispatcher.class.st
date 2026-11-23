"
The per-endpoint registry of named RPC operations this image is prepared to answer. Every connection has a dispatcher on each side — the server owns one, and a client brings one when it connects — so either image can be called: requests from the peer always arrive in the local dispatcher, which is also where handlers for callbacks and remote-tool services live next to the core object, collection and block services that install themselves automatically. A dispatcher also keeps the announcement-mirror services installed on it (see PRCAnnouncementService), one of each kind, because they notify the sessions of this dispatcher while the image announcer that feeds them is shared by everybody: one service per dispatcher is what keeps a single edit from reaching a session twice. A handler receives the decoded request parameters; the session-aware form also receives the connection the request arrived on, which is how a handler publishes exports owned by that session, sends notifications, or registers close callbacks.

Handlers never run on the connection's reader process. The connection decodes the request, admits it to bounded handler capacity, and invokes the handler in its own process with the parameters and the receiving connection; the handler's answer becomes the response to the caller. Unknown operation names signal an error, and re-registering a name replaces the previous handler. Registration is thread-safe, and a running handler may itself register operations or call back into the peer, because handler execution never holds the registry lock. Operations can also be dispatched locally, without a wire, for tests.

```smalltalk
""Target image: answer a named operation""
server dispatcher register: 'ping' do: [ :ignored | 'pong' ].

""Client image""
remote call: 'ping' with: nil timeoutMilliseconds: 3000.  ""=> 'pong'""
```

See `PRCServer>>#dispatcher` for the server side and `PRCConnection` for the client side, including how arriving requests are scheduled and how `call:with:timeoutMilliseconds:` invokes a peer operation. A session that installed a handler or an announcement mirror on me can take it back with unregister: and retireAnnouncementServices; a server stops doing that for its dispatcher when it stops.
"
Class {
	#name : 'PRCDispatcher',
	#superclass : 'Object',
	#instVars : [
		'handlers',
		'lock',
		'announcementServices'
	],
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'accessing' }
PRCDispatcher >> announcementServiceAt: aClass ifAbsentPut: aBlock [
	"Answer the service of aClass this dispatcher already runs, installing the one
	 aBlock builds only when there is none."

	^ self announcementServices at: aClass ifAbsentPut: aBlock
]

{ #category : 'accessing' }
PRCDispatcher >> announcementServiceAt: aClass install: aBlock [
	"Make the service aBlock builds the one this dispatcher routes to for aClass,
	 answering the service it replaces, if any. The bookkeeping lives here because
	 the replaced service has no way to learn that it was superseded."

	| previous |
	previous := self announcementServices at: aClass ifAbsent: [ nil ].
	self announcementServices at: aClass put: aBlock value.
	^ previous
]

{ #category : 'accessing' }
PRCDispatcher >> announcementServices [
	"The announcement-mirror services this dispatcher routes its subscribe and
	 unsubscribe operations to, keyed by service class. They belong to the
	 dispatcher because they notify the sessions built on it, and this image has one
	 announcer for everybody: one service per dispatcher is what keeps a single
	 edit from reaching a session twice."

	^ announcementServices ifNil: [ announcementServices := Dictionary new ]
]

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
	block ifNil: [ PRCUnknownMethodError signal: 'Unknown RPC method: ', methodName ].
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
	methodName isString ifFalse: [ PRCInvalidParametersError signal: 'RPC method name must be a string' ].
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
	methodName isString ifFalse: [ PRCInvalidParametersError signal: 'RPC method name must be a string' ].
	lock critical: [ handlers at: methodName put: aBlock ]
]

{ #category : 'registering' }
PRCDispatcher >> retireAnnouncementServices [
	"Stop the announcement mirrors installed on me and forget them. They subscribe to
	 this image's announcer on behalf of my sessions, so a dispatcher that no longer
	 serves anybody must not leave them watching: each one drops its subscribers and
	 unsubscribes itself, and I forget the pair so a later session installs its own."
	| services |
	
	services := lock critical: [
		| values |
		values := announcementServices 
			ifNotNil: [ announcementServices values asArray ]
			ifNil: [ #() ].
		announcementServices := nil.
		values ].

	services do: [ :each |
		[ each retire ]
		on: Error
		do: [ :ignored | nil ] ]
]

{ #category : 'registering' }
PRCDispatcher >> unregister: methodName [
	"Take away the handler this dispatcher answers for a name, answering the handler
	 it removed, if any. A handler that was installed for one connection has to be
	 removable by whoever installed it; without this a dispatcher would keep the
	 last handler of every name forever."

	^ lock critical: [ handlers removeKey: methodName ifAbsent: [ nil ] ]
]
