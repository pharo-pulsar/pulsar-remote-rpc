Class {
	#name : 'PRCContextEditNotifications',
	#superclass : 'Object',
	#instVars : [
		'messages',
		'announcements'
	],
	#category : 'PulsarRemoteRPC-Tests',
	#package : 'PulsarRemoteRPC-Tests'
}

{ #category : 'recording' }
PRCContextEditNotifications >> announce: anAnnouncement [

	announcements add: anAnnouncement.
	^ anAnnouncement
]

{ #category : 'accessing' }
PRCContextEditNotifications >> announcements [

	^ announcements
]

{ #category : 'recording' }
PRCContextEditNotifications >> inform: aString [

	messages add: aString
]

{ #category : 'initialization' }
PRCContextEditNotifications >> initialize [

	super initialize.
	messages := OrderedCollection new.
	announcements := OrderedCollection new
]

{ #category : 'accessing' }
PRCContextEditNotifications >> messages [

	^ messages
]

{ #category : 'recording' }
PRCContextEditNotifications >> notify: messageString at: locationInteger in: sourceString [

	messages add: messageString
]
