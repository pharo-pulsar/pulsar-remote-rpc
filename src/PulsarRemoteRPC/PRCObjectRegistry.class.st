"Strong references owned by one connection, each with a bounded lease."
Class {
	#name : #PRCObjectRegistry,
	#superclass : #Object,
	#instVars : [ 'objectsById', 'idsByObject', 'lastRenewedById', 'nextId', 'lock', 'clock', 'leaseMilliseconds' ],
	#category : #'PulsarRemoteRPC-References',
	#package : #PulsarRemoteRPC
}

{ #category : #initialization }
PRCObjectRegistry >> initialize [
	super initialize.
	objectsById := Dictionary new.
	idsByObject := IdentityDictionary new.
	lastRenewedById := Dictionary new.
	nextId := 0.
	lock := Mutex new.
	clock := [ Time millisecondClockValue ].
	leaseMilliseconds := 60000
]

{ #category : #accessing }
PRCObjectRegistry >> idFor: anObject [
	^ lock critical: [
		| identifier now |
		now := clock value.
		identifier := idsByObject at: anObject ifAbsent: [ nil ].
		identifier ifNotNil: [
			(self expiredId: identifier at: now)
				ifTrue: [ self removeIdUnlocked: identifier. identifier := nil ]
				ifFalse: [ lastRenewedById at: identifier put: now ] ].
		identifier ifNil: [
			nextId := nextId + 1.
			identifier := nextId.
			objectsById at: identifier put: anObject.
			idsByObject at: anObject put: identifier.
			lastRenewedById at: identifier put: now ].
		identifier ]
]

{ #category : #accessing }
PRCObjectRegistry >> objectAt: anIdentifier [
	^ lock critical: [
		| object now |
		(objectsById includesKey: anIdentifier)
			ifFalse: [ self error: 'Unknown or released RPC reference' ].
		now := clock value.
		(self expiredId: anIdentifier at: now) ifTrue: [
			self removeIdUnlocked: anIdentifier.
			self error: 'Expired RPC reference' ].
		object := objectsById at: anIdentifier.
		lastRenewedById at: anIdentifier put: now.
		object ]
]

{ #category : #accessing }
PRCObjectRegistry >> leaseMilliseconds: anInteger [
	(anInteger isInteger and: [ anInteger between: 1 and: 600000 ])
		ifFalse: [ self error: 'Invalid RPC lease duration' ].
	lock critical: [ leaseMilliseconds := anInteger ]
]

{ #category : #accessing }
PRCObjectRegistry >> clock: aBlock [
	lock critical: [ clock := aBlock ]
]

{ #category : #private }
PRCObjectRegistry >> expiredId: anIdentifier at: now [
	^ (Time milliseconds: now since: (lastRenewedById at: anIdentifier)) >= leaseMilliseconds
]

{ #category : #private }
PRCObjectRegistry >> removeIdUnlocked: anIdentifier [
	| object |
	object := objectsById removeKey: anIdentifier.
	idsByObject removeKey: object ifAbsent: [ ].
	lastRenewedById removeKey: anIdentifier
]

{ #category : #lifecycle }
PRCObjectRegistry >> renewIds: identifiers [
	^ lock critical: [
		| now missing renewed |
		now := clock value.
		missing := OrderedCollection new.
		renewed := 0.
		identifiers do: [ :identifier |
			(objectsById includesKey: identifier)
				ifTrue: [
					(self expiredId: identifier at: now)
						ifTrue: [ self removeIdUnlocked: identifier. missing add: identifier ]
						ifFalse: [ lastRenewedById at: identifier put: now. renewed := renewed + 1 ] ]
				ifFalse: [ missing add: identifier ] ].
		Dictionary newFrom: { 'renewed' -> renewed. 'missing' -> missing asArray } ]
]

{ #category : #lifecycle }
PRCObjectRegistry >> sweepExpired [
	^ lock critical: [
		| now expired |
		now := clock value.
		expired := objectsById keys select: [ :identifier | self expiredId: identifier at: now ].
		expired do: [ :identifier | self removeIdUnlocked: identifier ].
		expired size ]
]

{ #category : #accessing }
PRCObjectRegistry >> size [
	^ lock critical: [ objectsById size ]
]

{ #category : #lifecycle }
PRCObjectRegistry >> releaseId: anIdentifier [
	^ lock critical: [
		(objectsById includesKey: anIdentifier)
			ifTrue: [ self removeIdUnlocked: anIdentifier. true ]
			ifFalse: [ false ] ]
]

{ #category : #lifecycle }
PRCObjectRegistry >> clear [
	lock critical: [ objectsById removeAll. idsByObject removeAll. lastRenewedById removeAll ]
]
