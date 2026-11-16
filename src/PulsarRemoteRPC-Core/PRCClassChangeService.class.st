"
I mirror this image's class announcements onto remote PRC sessions.

PRCConnection installs me on its dispatcher and a peer asks for my traffic by sending Classes.subscribe; while any session is subscribed I listen to the image announcer and push one payload per event on the Classes.changed stream. I deliberately take only the announcements that name a real change to a class: added, removed, renamed, repackaged, commented, reparented, and definition-applied. Everything else SystemAnnouncer may broadcast - a test case running, a Calypso hierarchy redraw - must not push invalidation traffic to every peer.

Method events are not mine: they belong to PRCMethodChangeService and travel on Methods.changed.

Subclass of PRCAnnouncementService, which owns the subscriber set, the listening flag and the one-service-per-dispatcher rule. A peer that also wants method traffic sends Methods.subscribe.
"
Class {
	#name : 'PRCClassChangeService',
	#superclass : 'PRCAnnouncementService',
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'announcement handling' }
PRCClassChangeService >> classAdded: anAnnouncement [

	self notifyClassChange: 'added' for: anAnnouncement
]

{ #category : 'announcement handling' }
PRCClassChangeService >> classCommented: anAnnouncement [
	"Peers do read comments (PRCClassCatalogService answers them), so a comment
	 edit must invalidate their catalogs even though no definition changed."

	self notifyClassChange: 'modified' for: anAnnouncement
]

{ #category : 'announcement handling' }
PRCClassChangeService >> classModified: anAnnouncement [

	self notifyClassChange: 'modified' for: anAnnouncement
]

{ #category : 'announcement handling' }
PRCClassChangeService >> classParentRenamed: anAnnouncement [

	self notifyClassChange: 'modified' for: anAnnouncement
]

{ #category : 'announcements' }
PRCClassChangeService >> classPayloadFor: anAnnouncement change: changeString [
	"The identity environment key is the peer's hint for which binding of this
	 name to drop: the same name can be bound in two environments at once."

	| target environment |
	target := anAnnouncement classAffected.
	environment := target environment.
	^ Dictionary newFrom: {
			  ('kind' -> 'class').
			  ('change' -> changeString).
			  ('className' -> target name asString).
			  ('environmentKey' -> (environment ifNil: [ target name asString ] ifNotNil: [ :env | env identityHash printString ])) }
]

{ #category : 'announcement handling' }
PRCClassChangeService >> classRemoved: anAnnouncement [

	self notifyClassChange: 'removed' for: anAnnouncement
]

{ #category : 'announcement handling' }
PRCClassChangeService >> classRenamed: anAnnouncement [

	| payload |
	[
		payload := (self classPayloadFor: anAnnouncement change: 'renamed')
			           at: 'oldName' put: anAnnouncement oldName asString;
			           yourself ]
		on: Error
		do: [ :broken | ^ self ].
	self notifySubscribers: payload
]

{ #category : 'announcement handling' }
PRCClassChangeService >> classRepackaged: anAnnouncement [

	self notifyClassChange: 'repackaged' for: anAnnouncement
]

{ #category : 'operations' }
PRCClassChangeService >> notificationStream [

	^ 'Classes.changed'
]

{ #category : 'announcement handling' }
PRCClassChangeService >> notifyClassChange: changeString for: anAnnouncement [
	"One guard for the whole build. The announcer's ifCurtailed: keeps delivering
	 to the other subscribers but lets our exception reach the process that just
	 changed the class, and no notification is worth failing a refactor running
	 in this image. A payload we cannot build is a payload no peer can use."

	| payload |
	[ payload := self classPayloadFor: anAnnouncement change: changeString ]
		on: Error
		do: [ :broken | ^ self ].
	self notifySubscribers: payload
]

{ #category : 'announcement handling' }
PRCClassChangeService >> startListening [
	"One registration per announcement class, so the announcer does the dispatch
	 and no handler ever asks what kind of announcement it received."

	SystemAnnouncer uniqueInstance
		when: ClassAdded send: #classAdded: to: self;
		when: ClassRemoved send: #classRemoved: to: self;
		when: ClassRenamed send: #classRenamed: to: self;
		when: ClassRepackaged send: #classRepackaged: to: self;
		when: ClassCommented send: #classCommented: to: self;
		when: ClassParentRenamed send: #classParentRenamed: to: self;
		when: ClassModifiedClassDefinition send: #classModified: to: self;
		when: ClassModificationApplied send: #classModified: to: self
]

{ #category : 'operations' }
PRCClassChangeService >> subscribeOperation [

	^ 'Classes.subscribe'
]

{ #category : 'operations' }
PRCClassChangeService >> unsubscribeOperation [

	^ 'Classes.unsubscribe'
]
