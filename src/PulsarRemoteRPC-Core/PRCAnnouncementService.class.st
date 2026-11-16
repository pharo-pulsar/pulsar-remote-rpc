"
I am the shared subscription bookkeeping for the services that mirror one image's own system announcements onto remote PRC sessions.

My subclasses decide two things only: which announcements they take (startListening) and what payload an announcement becomes. Everything else lives here - one subscriber set per service, listening exactly once from the first subscription, stopping when the last subscriber disconnects, and dropping a session whose notification fails.

A dispatcher runs at most one service of each kind. installIfAbsentOn: is how connection setup gets one; installOn: takes the dispatcher over from a service of my kind that is already running there and retires it. One service per dispatcher is what the image announcer forces, since that announcer is shared by every session: two services of a kind would tell the same session the same thing twice.

Subclasses: PRCClassChangeService, PRCMethodChangeService
"
Class {
	#name : 'PRCAnnouncementService',
	#superclass : 'Object',
	#instVars : [
		'subscribers',
		'lock',
		'listening'
	],
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'instance creation' }
PRCAnnouncementService class >> installIfAbsentOn: aDispatcher [
	"Answer the service of mine that aDispatcher already runs, installing one only
	 the first time. Connection setup uses this: my subscribers are the sessions of
	 one dispatcher and my announcer is the whole image, so a service per dispatcher
	 already covers every session it holds, while a second one watching the same
	 announcer would push each event to the same sessions again."

	^ aDispatcher announcementServiceAt: self ifAbsentPut: [ self new registerOn: aDispatcher ]
]

{ #category : 'instance creation' }
PRCAnnouncementService class >> installOn: aDispatcher [
	"Answer a new service of mine running on aDispatcher. If that dispatcher already
	 runs one of my kind, mine takes over: see installOn: on the instance side."

	^ self new installOn: aDispatcher
]

{ #category : 'initialization' }
PRCAnnouncementService >> initialize [

	super initialize.
	subscribers := IdentitySet new.
	lock := Mutex new.
	listening := false
]

{ #category : 'registration' }
PRCAnnouncementService >> installOn: aDispatcher [
	"Take over this dispatcher''s change notifications for my kind: my operations
	 become the ones it advertises, and the service I replace stops notifying and
	 leaves the image announcer. Subscribers do not carry over: whoever installs a
	 service explicitly is the one that decides which sessions it wants told."

	| superseded |
	superseded := aDispatcher announcementServiceAt: self class install: [ self ].
	superseded ifNotNil: [ :retired | retired retire ].
	^ self registerOn: aDispatcher
]

{ #category : 'subscriptions' }
PRCAnnouncementService >> isListening [
	"Am I subscribed to this image's announcer right now? I start listening with the
	 first subscriber and stop with the last one going away, so the answer says
	 whether an edit in this image would be pushed out over the wire at all."

	^ listening
]

{ #category : 'notifying' }
PRCAnnouncementService >> notificationStream [
	"Name of the stream this service pushes its payloads on."

	self subclassResponsibility
]

{ #category : 'notifying' }
PRCAnnouncementService >> notifySubscribers: aPayload [
	"Send one payload to every subscribed session on this service's stream. A
	 session whose send fails is dropped here: a peer that is closing must not stall
	 the image that changed, and this sender is the one that knows the peer is gone."

	| recipients |
	aPayload ifNil: [ ^ self ].
	recipients := lock critical: [ subscribers asArray ].
	recipients do: [ :session |
			[ session notify: self notificationStream with: aPayload ]
				on: Error
				do: [ :ignored | self unsubscribe: session ] ]
]

{ #category : 'registration' }
PRCAnnouncementService >> registerOn: aDispatcher [
	"Advertise my subscribe and unsubscribe operations on this dispatcher and route
	 both to myself, so a session subscribes by name and drops out when it closes."

	aDispatcher
		register: self subscribeOperation withSessionDo: [ :ignored :session | self subscribe: session ];
		register: self unsubscribeOperation withSessionDo: [ :ignored :session | self unsubscribe: session ].
	^ self
]

{ #category : 'registration' }
PRCAnnouncementService >> retire [
	"This dispatcher routes to another service of my kind now. Drop the sessions I
	 was notifying and unsubscribe from this image''s announcer, which is the only
	 thing still reaching me: a retired service that kept listening would build
	 payloads for nobody."

	self unsubscribeAll
]

{ #category : 'subscriptions' }
PRCAnnouncementService >> startListening [
	"Register this service's announcement handlers on the image announcer. Called
	 under the subscription lock, so a subclass registers exactly once per service
	 instance."

	self subclassResponsibility
]

{ #category : 'subscriptions' }
PRCAnnouncementService >> stopListening [
	"Removing the subscriber drops every registration startListening made, whatever
	 the announcement classes were, so a subclass never lists them twice."

	SystemAnnouncer uniqueInstance unsubscribe: self
]

{ #category : 'subscriptions' }
PRCAnnouncementService >> subscribe: session [
	"Add this one connection once, start listening to this image's announcer on the
	 first subscription, and unsubscribe automatically when the session closes.
	 Answer whether a subscription was newly added."

	| added |
	added := lock critical: [
			         (subscribers includes: session)
				         ifTrue: [ false ]
				         ifFalse: [
						         subscribers add: session.
						         listening ifFalse: [
								         self startListening.
								         listening := true ].
						         true ] ].
	added ifTrue: [ session addOnClose: [ self unsubscribe: session ] ].
	^ added
]

{ #category : 'notifying' }
PRCAnnouncementService >> subscribeOperation [
	"Operation name a remote session calls to start receiving my notifications."

	self subclassResponsibility
]

{ #category : 'subscriptions' }
PRCAnnouncementService >> subscriberCount [

	^ lock critical: [ subscribers size ]
]

{ #category : 'subscriptions' }
PRCAnnouncementService >> unsubscribe: session [
	"Remove this connection and stop listening when no subscriber remains. Answer
	 whether the connection had been subscribed."

	^ lock critical: [
			  (subscribers includes: session)
				  ifFalse: [ false ]
				  ifTrue: [
						  subscribers remove: session.
						  (subscribers isEmpty and: [ listening ]) ifTrue: [
								  self stopListening.
								  listening := false ].
						  true ] ]
]

{ #category : 'subscriptions' }
PRCAnnouncementService >> unsubscribeAll [
	"Drop every subscriber and stop watching this image's announcer. Retiring a service
	 uses this: leaving the announcer pointed at a service nobody talks to would keep
	 building payloads for nobody, and a subscriber that is already gone cannot be
	 unsubscribed one by one anyway."

	lock critical: [
			subscribers := IdentitySet new.
			listening ifTrue: [
					self stopListening.
					listening := false ] ]
]

{ #category : 'notifying' }
PRCAnnouncementService >> unsubscribeOperation [
	"Operation name a remote session calls to stop receiving my notifications."

	self subclassResponsibility
]
