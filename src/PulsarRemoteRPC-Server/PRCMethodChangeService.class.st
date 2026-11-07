"
Optional per-session method change notifications. Subscribe from the client after installation on the server dispatcher. The target observes system method announcements and sends asynchronous Methods.changed notifications to subscribed sessions. Unsubscribe or disconnect removes that session's subscription.

Target image:
    PRCMethodChangeService installOn: server dispatcher.

Client image:
    remote dispatcher register: 'Methods.changed' do: [ :event | Transcript show: event printString ].
    remote call: 'Methods.subscribe' with: nil timeoutMilliseconds: 3000.

The handler does not wait for a round trip inside the system announcer.
"
Class {
	#name : 'PRCMethodChangeService',
	#superclass : 'Object',
	#instVars : [
		'subscribers',
		'lock',
		'listening'
	],
	#category : 'PulsarRemoteRPC-Server',
	#package : 'PulsarRemoteRPC-Server'
}

{ #category : 'registration' }
PRCMethodChangeService class >> installOn: aDispatcher [
	"Install Methods.subscribe and Methods.unsubscribe on the target dispatcher. Keep the returned instance if the owner needs subscriberCount diagnostics."
	^ self new installOn: aDispatcher
]

{ #category : 'initialization' }
PRCMethodChangeService >> initialize [
	super initialize.
	subscribers := IdentitySet new.
	lock := Mutex new.
	listening := false
]

{ #category : 'registration' }
PRCMethodChangeService >> installOn: aDispatcher [
	aDispatcher
		register: 'Methods.subscribe' withSessionDo: [ :ignored :session | self subscribe: session ];
		register: 'Methods.unsubscribe' withSessionDo: [ :ignored :session | self unsubscribe: session ].
	^ self
]

{ #category : 'announcements' }
PRCMethodChangeService >> methodChanged: announcement [
	"Copy a method event into className, side, selector and change fields and notify each subscribed session. An unsuccessful send removes that subscriber."
	| origin className side change payload recipients |
	origin := announcement methodOrigin.
	(origin isKindOf: Class) ifTrue: [
		className := origin name asString.
		side := 'instance' ] ifFalse: [
		(origin isKindOf: Metaclass) ifFalse: [ ^ self ].
		className := origin instanceSide name asString.
		side := 'class' ].
	change := (announcement isKindOf: MethodAdded)
		ifTrue: [ 'added' ]
		ifFalse: [ (announcement isKindOf: MethodRemoved)
			ifTrue: [ 'removed' ] ifFalse: [ 'modified' ] ].
	payload := Dictionary newFrom: {
		'className' -> className. 'side' -> side.
		'selector' -> announcement selector asString. 'change' -> change }.
	recipients := lock critical: [ subscribers asArray ].
	recipients do: [ :session |
		[ session notify: 'Methods.changed' with: payload ]
			on: Error do: [ :ignored | self unsubscribe: session ] ]
]

{ #category : 'subscription' }
PRCMethodChangeService >> subscribe: session [
	"Add this one connection once, start listening to method announcements on first subscription, and arrange automatic unsubscribe on disconnect. Answer whether a subscription was newly added."
	| added |
	added := lock critical: [
		(subscribers includes: session) ifTrue: [ false ] ifFalse: [
			subscribers add: session.
			listening ifFalse: [
				SystemAnnouncer uniqueInstance
					when: MethodAdded , MethodModified , MethodRemoved
					send: #methodChanged: to: self.
				listening := true ].
			true ] ].
	added ifTrue: [ session addOnClose: [ self unsubscribe: session ] ].
	^ added
]

{ #category : 'accessing' }
PRCMethodChangeService >> subscriberCount [
	^ lock critical: [ subscribers size ]
]

{ #category : 'subscription' }
PRCMethodChangeService >> unsubscribe: session [
	"Remove this connection and stop listening to the system announcer when no subscribers remain. Answer whether the connection had been subscribed."
	^ lock critical: [
		(subscribers includes: session) ifFalse: [ false ] ifTrue: [
			subscribers remove: session.
			(subscribers isEmpty and: [ listening ]) ifTrue: [
				SystemAnnouncer uniqueInstance unsubscribe: self.
				listening := false ].
			true ] ]
]
