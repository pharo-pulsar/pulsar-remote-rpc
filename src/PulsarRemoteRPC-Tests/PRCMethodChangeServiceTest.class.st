"
The service that mirrors this image's method announcements onto subscribed peers.

A method payload has to say which class the method really lives on and which side of it it belongs to, because that is what lets a peer drop exactly the catalog entry that went stale. I check that here against the announcements themselves, with a stub session instead of a socket.
"
Class {
	#name : 'PRCMethodChangeServiceTest',
	#superclass : 'TestCase',
	#instVars : [
		'service',
		'session',
		'created'
	],
	#category : 'PulsarRemoteRPC-Tests',
	#package : 'PulsarRemoteRPC-Tests'
}

{ #category : 'initialization' }
PRCMethodChangeServiceTest >> setUp [

	super setUp.
	session := PRCChangeSessionStub new.
	created := OrderedCollection new.
	service := PRCMethodChangeService new.
	service subscribe: session.
	created add: service
]

{ #category : 'initialization' }
PRCMethodChangeServiceTest >> tearDown [

	created do: [ :each | each unsubscribeAll ].
	super tearDown
]

{ #category : 'payloads' }
PRCMethodChangeServiceTest >> testAMethodOnTheClassSideSaysClassAndNamesTheClassItExtends [
	"A peer keys its catalog by the class it asked about, so a class-side method has
	 to name PRCEditFixture and say class, not PRCEditFixture class."

	service methodAdded: (MethodAdded method: PRCEditFixture class >> #answer).
	self assert: (self theOnePayload at: 'className') equals: 'PRCEditFixture'.
	self assert: (self theOnePayload at: 'side') equals: 'class'.
	self assert: (self theOnePayload at: 'selector') equals: 'answer'
]

{ #category : 'payloads' }
PRCMethodChangeServiceTest >> testAMethodOnTheInstanceSideIsDescribedByItsClassSelectorAndSide [

	service methodAdded: (MethodAdded method: PRCEditFixture >> #value).
	self assert: (self theOnePayload at: 'kind') equals: 'method'.
	self assert: (self theOnePayload at: 'change') equals: 'added'.
	self assert: (self theOnePayload at: 'className') equals: 'PRCEditFixture'.
	self assert: (self theOnePayload at: 'side') equals: 'instance'.
	self assert: (self theOnePayload at: 'selector') equals: 'value'
]

{ #category : 'payloads' }
PRCMethodChangeServiceTest >> testAMethodRecompileSaysModified [
	"What a peer needs from a recompile is the class, the selector and the word
	 modified; the diff itself is not part of the notification, so both versions of
	 the method here are the one that is in the image now."

	service methodModified: (MethodModified
			 methodChangedFrom: PRCEditFixture >> #value
			 to: PRCEditFixture >> #value
			 oldProtocol: (PRCEditFixture protocolOfSelector: #value)).
	self assert: (self theOnePayload at: 'change') equals: 'modified'.
	self assert: (self theOnePayload at: 'selector') equals: 'value'
]

{ #category : 'payloads' }
PRCMethodChangeServiceTest >> testAMethodRemovalSaysRemoved [

	service methodRemoved: (MethodRemoved methodRemoved: PRCEditFixture >> #value origin: PRCEditFixture).
	self assert: (self theOnePayload at: 'change') equals: 'removed'.
	self assert: (self theOnePayload at: 'className') equals: 'PRCEditFixture'.
	self assert: (self theOnePayload at: 'side') equals: 'instance'
]

{ #category : 'wire' }
PRCMethodChangeServiceTest >> testMyStreamAndOperationNames [

	self assert: service notificationStream equals: 'Methods.changed'.
	self assert: service subscribeOperation equals: 'Methods.subscribe'.
	self assert: service unsubscribeOperation equals: 'Methods.unsubscribe'
]

{ #category : 'announcements' }
PRCMethodChangeServiceTest >> testRecategorisingAMethodNotifiesNothing [
	"The method text did not change, so no peer has a stale entry to drop."

	SystemAnnouncer uniqueInstance announce:
		(MethodRecategorized method: PRCEditFixture >> #value oldProtocol: (PRCEditFixture protocolOfSelector: #value)).
	self assert: session notifications isEmpty
]

{ #category : 'announcements' }
PRCMethodChangeServiceTest >> testRecategorisingAndRepackagingAMethodNotifyNothing [
	"The method text did not change, so no peer has a stale entry to drop."

	service startListening.
	SystemAnnouncer uniqueInstance announce:
		(MethodRecategorized method: PRCEditFixture >> #value oldProtocol: (PRCEditFixture protocolOfSelector: #value)).
	self assert: session notifications isEmpty
]

{ #category : 'initialization' }
PRCMethodChangeServiceTest >> theOnePayload [
	"The payload my session was just told, and nothing else: an announcement that
	 describes more than one change, or none, is a change in behaviour too."

	self assert: session notificationPayloads size equals: 1.
	^ session notificationPayloads first
]
