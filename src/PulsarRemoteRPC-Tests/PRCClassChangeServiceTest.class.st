"
The service that mirrors this image's class announcements onto subscribed peers.

I check what a peer is told, without a socket: a stub session records the payloads, and I hand the service the announcements this image would deliver. That way the payload shape, the announcements I deliberately ignore, and the subscriptions I keep are all pinned here rather than in a live two-image session.
"
Class {
	#name : 'PRCClassChangeServiceTest',
	#superclass : 'TestCase',
	#instVars : [
		'service',
		'session',
		'dispatcher',
		'created'
	],
	#category : 'PulsarRemoteRPC-Tests',
	#package : 'PulsarRemoteRPC-Tests'
}

{ #category : 'initialization' }
PRCClassChangeServiceTest >> newListeningService [
	"A service of the class under test that watches the image announcer for the
	 duration of one test, and is taken off it again in tearDown."

	| newService |
	newService := PRCClassChangeService new.
	newService subscribe: session.
	created add: newService.
	^ newService
]

{ #category : 'initialization' }
PRCClassChangeServiceTest >> newServiceInstalledOn: aDispatcher [

	| installed |
	installed := PRCClassChangeService installOn: aDispatcher.
	created add: installed.
	^ installed
]

{ #category : 'initialization' }
PRCClassChangeServiceTest >> setUp [

	super setUp.
	session := PRCChangeSessionStub new.
	created := OrderedCollection new.
	service := self newListeningService
]

{ #category : 'initialization' }
PRCClassChangeServiceTest >> tearDown [

	created do: [ :each | each unsubscribeAll ].
	super tearDown
]

{ #category : 'payloads' }
PRCClassChangeServiceTest >> testACommentEditCountsAsModified [
	"Peers read comments through the class catalog, so a comment edit has to make
	 their catalog entry stale even though no definition changed."

	service classCommented: (ClassCommented classCommented: PRCEditFixture).
	self assert: (session notificationPayloads first at: 'change') equals: 'modified'
]

{ #category : 'subscriptions' }
PRCClassChangeServiceTest >> testASessionIsSubscribedOnlyOnce [
	"My setUp session is already subscribed, so this one counts on top of it."

	| other |
	other := PRCChangeSessionStub new.
	self assert: (service subscribe: other).
	self deny: (service subscribe: other).
	self assert: service subscriberCount equals: 2
]

{ #category : 'payloads' }
PRCClassChangeServiceTest >> testASessionThatCannotBeToldIsDropped [
	"A peer that is going away answers nothing; the service stops notifying it
	 rather than failing the announcement that started all this."

	session raiseOnNotify: true.
	service classAdded: (ClassAdded class: PRCEditFixture).
	self assert: service subscriberCount equals: 0.
	self assert: session notifications isEmpty
]

{ #category : 'payloads' }
PRCClassChangeServiceTest >> testAnAnnouncementThatCannotBeDescribedNotifiesNothing [
	"An announcement about a class that is no longer here cannot be described, and
	 a payload we cannot build is a payload no peer can use. What matters is that the
	 failure stays here: it must not reach the process that just changed the class."

	service classRenamed: (ClassRenamed class: nil oldName: 'PRCGone' newName: 'PRCBack').
	self assert: session notifications isEmpty
]

{ #category : 'announcements' }
PRCClassChangeServiceTest >> testAnnouncementsIDoNotSubscribeToNotifyNothing [
	"A method being recategorised, or Calypso redrawing an override list, changes no
	 definition a peer has cached. Registering one announcement class per real event
	 is what keeps that traffic off the wire: my session is subscribed and watching,
	 and still hears nothing."

	SystemAnnouncer uniqueInstance announce:
		(MethodRecategorized method: PRCEditFixture >> #value oldProtocol: (PRCEditFixture protocolOfSelector: #value)).
	SystemAnnouncer uniqueInstance announce: (ClyOverriddenMethodChanged method: PRCEditFixture >> #value).
	self assert: session notifications isEmpty
]

{ #category : 'payloads' }
PRCClassChangeServiceTest >> testClassAddedPayloadNamesTheClassAndItsEnvironment [

	service classAdded: (ClassAdded class: PRCEditFixture).
	self assert: session notificationPayloads size equals: 1.
	self assert: (session notificationPayloads first at: 'kind') equals: 'class'.
	self assert: (session notificationPayloads first at: 'change') equals: 'added'.
	self assert: (session notificationPayloads first at: 'className') equals: 'PRCEditFixture'.
	self
		assert: (session notificationPayloads first at: 'environmentKey')
		equals: PRCEditFixture environment identityHash printString
]

{ #category : 'payloads' }
PRCClassChangeServiceTest >> testClassRemovedPayloadSaysRemoved [

	service classRemoved: (ClassRemoved class: PRCEditFixture).
	self assert: (session notificationPayloads first at: 'change') equals: 'removed'.
	self assert: (session notificationPayloads first at: 'className') equals: 'PRCEditFixture'
]

{ #category : 'wire' }
PRCClassChangeServiceTest >> testConnectionSetupKeepsOneServicePerDispatcher [

	| first second |
	dispatcher := PRCDispatcher new.
	first := PRCClassChangeService installIfAbsentOn: dispatcher.
	created add: first.
	second := PRCClassChangeService installIfAbsentOn: dispatcher.
	self assert: second == first
]

{ #category : 'wire' }
PRCClassChangeServiceTest >> testInstallingOnADispatcherRetiresTheServiceItReplaces [
	"One announcer per image, so two services of a kind on one dispatcher would tell
	 the same session the same thing twice."

	| first second |
	dispatcher := PRCDispatcher new.
	first := self newServiceInstalledOn: dispatcher.
	dispatcher dispatch: 'Classes.subscribe' with: nil in: session.
	self assert: first subscriberCount equals: 1.
	second := self newServiceInstalledOn: dispatcher.
	self deny: second == first.
	self assert: first subscriberCount equals: 0.
	dispatcher dispatch: 'Classes.subscribe' with: nil in: session.
	self assert: second subscriberCount equals: 1
]

{ #category : 'wire' }
PRCClassChangeServiceTest >> testMyStreamAndOperationNames [

	self assert: service notificationStream equals: 'Classes.changed'.
	self assert: service subscribeOperation equals: 'Classes.subscribe'.
	self assert: service unsubscribeOperation equals: 'Classes.unsubscribe'
]

{ #category : 'payloads' }
PRCClassChangeServiceTest >> testRenamedPayloadCarriesTheOldName [

	service classRenamed: (ClassRenamed class: PRCEditFixture oldName: 'PRCOldName' newName: 'PRCEditFixture').
	self assert: (session notificationPayloads first at: 'change') equals: 'renamed'.
	self assert: (session notificationPayloads first at: 'oldName') equals: 'PRCOldName'.
	self assert: (session notificationPayloads first at: 'className') equals: 'PRCEditFixture'
]

{ #category : 'payloads' }
PRCClassChangeServiceTest >> testRepackagedPayloadSaysRepackaged [

	service classRepackaged: (ClassRepackaged classRepackaged: PRCEditFixture oldTag: nil newTag: nil).
	self assert: (session notificationPayloads first at: 'change') equals: 'repackaged'
]

{ #category : 'subscriptions' }
PRCClassChangeServiceTest >> testSessionCloseDropsItsSubscription [

	| other |
	other := PRCChangeSessionStub new.
	service subscribe: other.
	self assert: service subscriberCount equals: 2.
	other close.
	self assert: service subscriberCount equals: 1
]

{ #category : 'wire' }
PRCClassChangeServiceTest >> testSessionsSubscribeAndUnsubscribeThroughTheDispatcher [

	| installed |
	dispatcher := PRCDispatcher new.
	installed := self newServiceInstalledOn: dispatcher.
	dispatcher dispatch: 'Classes.subscribe' with: nil in: session.
	self assert: installed subscriberCount equals: 1.
	dispatcher dispatch: 'Classes.unsubscribe' with: nil in: session.
	self assert: installed subscriberCount equals: 0
]
