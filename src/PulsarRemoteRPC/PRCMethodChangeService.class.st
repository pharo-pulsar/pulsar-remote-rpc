"Opt-in per-session method change notifications from the image's system announcer."
Class {
	#name : #PRCMethodChangeService,
	#superclass : #Object,
	#instVars : [ 'subscribers', 'lock', 'listening' ],
	#category : #'PulsarRemoteRPC-Catalog',
	#package : #PulsarRemoteRPC
}

{ #category : #registration }
PRCMethodChangeService class >> installOn: aDispatcher [
	^ self new installOn: aDispatcher
]

{ #category : #initialization }
PRCMethodChangeService >> initialize [
	super initialize.
	subscribers := IdentitySet new.
	lock := Mutex new.
	listening := false
]

{ #category : #registration }
PRCMethodChangeService >> installOn: aDispatcher [
	aDispatcher
		register: 'Methods.subscribe' withSessionDo: [ :ignored :session | self subscribe: session ];
		register: 'Methods.unsubscribe' withSessionDo: [ :ignored :session | self unsubscribe: session ].
	^ self
]

{ #category : #subscription }
PRCMethodChangeService >> subscribe: session [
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

{ #category : #subscription }
PRCMethodChangeService >> unsubscribe: session [
	^ lock critical: [
		(subscribers includes: session) ifFalse: [ false ] ifTrue: [
			subscribers remove: session.
			(subscribers isEmpty and: [ listening ]) ifTrue: [
				SystemAnnouncer uniqueInstance unsubscribe: self.
				listening := false ].
			true ] ]
]

{ #category : #accessing }
PRCMethodChangeService >> subscriberCount [
	^ lock critical: [ subscribers size ]
]

{ #category : #announcements }
PRCMethodChangeService >> methodChanged: announcement [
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
