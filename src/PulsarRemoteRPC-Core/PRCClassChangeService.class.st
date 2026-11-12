"
Notify subscribed client sessions about changes to classes, methods and the class environment.

Mirrors the method-change service pattern: subscribe once to the system announcer, copy each event into a small payload, and send it one-way to every subscribed session. Class events drive environment mirror invalidation; method events drive class catalog invalidation.
"
Class {
	#name : 'PRCClassChangeService',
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
PRCClassChangeService class >> installOn: aDispatcher [
	^ self new installOn: aDispatcher
]

{ #category : 'announcements' }
PRCClassChangeService >> changed: announcement [
	| payload |
	( announcement isKindOf: ClassAnnouncement )
		ifTrue: [ ^ self notify: 'Classes.changed' with: ( self classPayloadFor: announcement ) ].
	( ( announcement isKindOf: MethodAdded )
		or: [ ( announcement isKindOf: MethodModified )
		or: [ announcement isKindOf: MethodRemoved ] ] )
		ifTrue: [
			payload := self methodPayloadFor: announcement.
			payload ifNil: [ ^ self ].
			payload at: 'kind' put: 'method'.
			^ self notify: 'Classes.changed' with: payload ]
]

{ #category : 'announcements' }
PRCClassChangeService >> classPayloadFor: announcement [
	| target className change payload |
	target := [ announcement classAffected ] on: Exception do: [ :error | nil ].
	target ifNil: [ ^ nil ].
	className := [ target name asString ] on: Exception do: [ :error | nil ].
	className ifNil: [ ^ nil ].
	change := ( announcement isKindOf: ClassAdded )
		ifTrue: [ 'added' ]
		ifFalse: [ ( announcement isKindOf: ClassRemoved )
			ifTrue: [ 'removed' ]
			ifFalse: [ ( announcement isKindOf: ClassRenamed )
				ifTrue: [ 'renamed' ]
				ifFalse: [ ( announcement isKindOf: ClassRepackaged )
					ifTrue: [ 'repackaged' ]
					ifFalse: [ 'modified' ] ] ] ].
	payload := Dictionary newFrom: {
		'kind' -> 'class'. 'change' -> change. 'className' -> className }.
	( announcement isKindOf: ClassRenamed ) ifTrue: [
		payload at: 'oldName' put: ( [ announcement oldName asString ] on: Exception do: [ :error | '' ] ) ].
	payload at: 'environmentKey' put: ( [ target environment identityHash printString ] on: Exception do: [ :error | '' ] ).
	^ payload
]

{ #category : 'initialization' }
PRCClassChangeService >> initialize [
	super initialize.
	subscribers := IdentitySet new.
	lock := Mutex new.
	listening := false
]

{ #category : 'initialization' }
PRCClassChangeService >> installOn: aDispatcher [
	aDispatcher
		register: 'Classes.subscribe' withSessionDo: [ :ignored :session | self subscribe: session ];
		register: 'Classes.unsubscribe' withSessionDo: [ :ignored :session | self unsubscribe: session ].
	^ self
]

{ #category : 'announcements' }
PRCClassChangeService >> methodPayloadFor: announcement [
	| origin className side change |
	origin := announcement methodOrigin.
	( origin isKindOf: Class )
		ifTrue: [ className := origin name asString. side := 'instance' ]
		ifFalse: [
			( origin isKindOf: Metaclass ) ifFalse: [ ^ nil ].
			className := origin instanceSide name asString.
			side := 'class' ].
	change := ( announcement isKindOf: MethodAdded )
		ifTrue: [ 'added' ]
		ifFalse: [ ( announcement isKindOf: MethodRemoved )
			ifTrue: [ 'removed' ]
			ifFalse: [ 'modified' ] ].
	^ Dictionary newFrom: {
		'className' -> className. 'side' -> side.
		'selector' -> announcement selector asString. 'change' -> change }
]

{ #category : 'announcements' }
PRCClassChangeService >> notify: streamName with: payload [
	| recipients |
	payload ifNil: [ ^ self ].
	recipients := lock critical: [ subscribers asArray ].
	recipients do: [ :session |
		[ session notify: streamName with: payload ]
			on: Error do: [ :ignored | self unsubscribe: session ] ]
]

{ #category : 'subscriptions' }
PRCClassChangeService >> subscribe: session [
	| added |
	added := lock critical: [
		( subscribers includes: session ) ifTrue: [ false ] ifFalse: [
			subscribers add: session.
			listening ifFalse: [
				SystemAnnouncer uniqueInstance
					when: ClassAnnouncement , MethodAdded , MethodModified , MethodRemoved
					send: #changed: to: self.
				listening := true ].
			true ] ].
	added ifTrue: [ session addOnClose: [ self unsubscribe: session ] ].
	^ added
]

{ #category : 'subscriptions' }
PRCClassChangeService >> subscriberCount [
	^ lock critical: [ subscribers size ]
]

{ #category : 'subscriptions' }
PRCClassChangeService >> unsubscribe: session [
	^ lock critical: [
		( subscribers includes: session ) ifFalse: [ false ] ifTrue: [
			subscribers remove: session.
			( subscribers isEmpty and: [ listening ] ) ifTrue: [
				SystemAnnouncer uniqueInstance unsubscribe: self.
				listening := false ].
			true ] ]
]
