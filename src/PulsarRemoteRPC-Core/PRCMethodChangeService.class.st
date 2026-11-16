"
I mirror this image's method announcements onto remote PRC sessions.

I am installed the way the class service is, by PRCConnection on its dispatcher, and a peer asks for my traffic with Methods.subscribe; while any session is subscribed I push one payload per method event on the Methods.changed stream. A payload carries className, side, selector and change so the peer can drop exactly the catalog entry that went stale.

Keeping me apart from PRCClassChangeService is what lets a peer that only browses class definitions skip the compile traffic of a busy image: PRCConnection asks for both streams when it connects, and an image that wants only one sends one subscribe of its own instead.

Subclass of PRCAnnouncementService, which owns the subscriber set, the listening flag and the one-service-per-dispatcher rule.
"
Class {
	#name : 'PRCMethodChangeService',
	#superclass : 'PRCAnnouncementService',
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'announcement handling' }
PRCMethodChangeService >> methodAdded: anAnnouncement [

	self notifyMethodChange: 'added' for: anAnnouncement
]

{ #category : 'announcement handling' }
PRCMethodChangeService >> methodModified: anAnnouncement [

	self notifyMethodChange: 'modified' for: anAnnouncement
]

{ #category : 'announcements' }
PRCMethodChangeService >> methodPayloadFor: anAnnouncement change: changeString [
	"origin is where the method really lives, which for an extension method is
	 not the class the announcement names. Asking the metamodel for the side is
	 not a payload guard, it is the answer, so this test stays."

	| origin |
	origin := anAnnouncement methodOrigin.
	^ Dictionary newFrom: {
			  ('kind' -> 'method').
			  ('change' -> changeString).
			  ('className' -> origin instanceSide name asString).
			  ('side' -> (origin class == Metaclass
				    ifTrue: [ 'class' ]
				    ifFalse: [ 'instance' ])).
			  ('selector' -> anAnnouncement selector asString) }
]

{ #category : 'announcement handling' }
PRCMethodChangeService >> methodRemoved: anAnnouncement [

	self notifyMethodChange: 'removed' for: anAnnouncement
]

{ #category : 'operations' }
PRCMethodChangeService >> notificationStream [

	^ 'Methods.changed'
]

{ #category : 'announcement handling' }
PRCMethodChangeService >> notifyMethodChange: changeString for: anAnnouncement [
	"One guard for the whole build: a notification must never fail the compile,
	 remove or refactor running in this image (see PRCClassChangeService)."

	| payload |
	[ payload := self methodPayloadFor: anAnnouncement change: changeString ]
		on: Error
		do: [ :broken | ^ self ].
	self notifySubscribers: payload
]

{ #category : 'announcement handling' }
PRCMethodChangeService >> startListening [
	"One registration per announcement class, so the announcer does the dispatch
	 and no handler ever asks what kind of announcement it received."

	SystemAnnouncer uniqueInstance
		when: MethodAdded send: #methodAdded: to: self;
		when: MethodModified send: #methodModified: to: self;
		when: MethodRemoved send: #methodRemoved: to: self
]

{ #category : 'operations' }
PRCMethodChangeService >> subscribeOperation [

	^ 'Methods.subscribe'
]

{ #category : 'operations' }
PRCMethodChangeService >> unsubscribeOperation [

	^ 'Methods.unsubscribe'
]
