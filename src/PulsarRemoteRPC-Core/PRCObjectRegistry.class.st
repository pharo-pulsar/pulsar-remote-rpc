"
Strong owner-side table from per-session integer ID to exported object, with identity reverse lookup. Normal automatic exports stay alive until the receiving side reports that its last reachable reference was collected, or the session closes. An explicit export is pinned even before it is sent; release it if transmission never happens. A separate opt-in lease mode exists for compatibility, but default lifetime has no pause-sensitive timeout.

Each publication advances an ID generation. A queued Object.drop carries the generation observed by the client and only removes a matching current publication. Encoding failures roll back that publication without removing older explicit holds. Releasing the registry entry removes only this session's root; another application root may still retain the object.
"
Class {
	#name : 'PRCObjectRegistry',
	#superclass : 'Object',
	#instVars : [
		'objectsById',
		'idsByObject',
		'lastRenewedById',
		'generationsById',
		'explicitIds',
		'nextId',
		'nextGeneration',
		'lock',
		'clock',
		'leaseMilliseconds'
	],
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'private' }
PRCObjectRegistry >> automaticIdFor: anObject [
^ self idFor: anObject explicit: false
]

{ #category : 'private' }
PRCObjectRegistry >> clear [
lock critical: [ objectsById removeAll. idsByObject removeAll.
    lastRenewedById removeAll. generationsById removeAll. explicitIds removeAll ]
]

{ #category : 'private' }
PRCObjectRegistry >> clock: aBlock [
lock critical: [ clock := aBlock ]
]

{ #category : 'private' }
PRCObjectRegistry >> dropReferences: references [
	"Acknowledge missing IDs and matching generations. Ignore a stale generation without acknowledging it, so the client keeps the newer reference live."
^ lock critical: [
    | acknowledged |
    acknowledged := OrderedCollection new.
    references do: [ :entry |
        | generation |
        generation := generationsById at: entry first ifAbsent: [ nil ].
        (generation isNil or: [ generation = entry second ]) ifTrue: [
            generation ifNotNil: [ self removeIdUnlocked: entry first ].
            acknowledged add: entry ] ].
    acknowledged asArray ]
]

{ #category : 'private' }
PRCObjectRegistry >> expiredId: anIdentifier at: now [
leaseMilliseconds ifNil: [ ^ false ].
^ (Time milliseconds: now since: (lastRenewedById at: anIdentifier)) >= leaseMilliseconds
]

{ #category : 'accessing' }
PRCObjectRegistry >> exportedIdFor: anObject [
	"Answer the identifier already published for anObject without registering a
	new one, or nil when nothing is published. The copy policy uses this so a
	container the peer already holds keeps its reference and aliasing."
^ lock critical: [
	| identifier now |
	identifier := idsByObject at: anObject ifAbsent: [ nil ].
	identifier ifNil: [ nil ] ifNotNil: [ :id |
		now := clock value.
		( self expiredId: id at: now )
			ifTrue: [ nil ]
			ifFalse: [ id ] ] ]
]

{ #category : 'private' }
PRCObjectRegistry >> idFor: anObject [
^ self idFor: anObject explicit: true
]

{ #category : 'private' }
PRCObjectRegistry >> idFor: anObject explicit: explicit [
	"Use object identity, not equality. An explicit export remains pinned even if frame encoding later fails; automatic exports may be rolled back before publication."
^ lock critical: [
    | identifier now |
    now := clock value.
    identifier := idsByObject at: anObject ifAbsent: [ nil ].
    identifier ifNotNil: [
        (self expiredId: identifier at: now)
            ifTrue: [ self removeIdUnlocked: identifier. identifier := nil ] ].
    identifier ifNil: [
        nextId := nextId + 1.
        identifier := nextId.
        objectsById at: identifier put: anObject.
        idsByObject at: anObject put: identifier.
        generationsById at: identifier put: 0 ].
    explicit ifTrue: [ explicitIds add: identifier ].
    lastRenewedById at: identifier put: now.
    identifier ]
]

{ #category : 'private' }
PRCObjectRegistry >> initialize [
super initialize.
objectsById := Dictionary new.
idsByObject := IdentityDictionary new.
lastRenewedById := Dictionary new.
generationsById := Dictionary new.
explicitIds := Set new.
nextId := 0.
nextGeneration := 0.
lock := Mutex new.
clock := [ Time millisecondClockValue ].
leaseMilliseconds := nil
]

{ #category : 'private' }
PRCObjectRegistry >> leaseMilliseconds: anInteger [
(anInteger isInteger and: [ anInteger between: 1 and: 600000 ])
    ifFalse: [ PRCConfigurationError signal: 'Invalid RPC lease duration' ].
lock critical: [ leaseMilliseconds := anInteger ]
]

{ #category : 'private' }
PRCObjectRegistry >> objectAt: anIdentifier [
^ lock critical: [
    | now |
    (objectsById includesKey: anIdentifier)
        ifFalse: [ PRCReferenceExpired signal: 'Unknown or released RPC reference' ].
    now := clock value.
    (self expiredId: anIdentifier at: now) ifTrue: [
        self removeIdUnlocked: anIdentifier.
        PRCReferenceExpired signal: 'Expired RPC reference' ].
    lastRenewedById at: anIdentifier put: now.
    objectsById at: anIdentifier ]
]

{ #category : 'private' }
PRCObjectRegistry >> publishId: identifier into: publications [
	"Assign one generation per ID per outgoing frame and remember its previous generation for rollback. Re-publication makes any in-flight older drop harmless."
^ lock critical: [
    | entry previous |
    entry := publications at: identifier ifAbsent: [ nil ].
    entry ifNil: [
        previous := generationsById at: identifier ifAbsent: [ PRCReferenceExpired signal: 'Released RPC reference' ].
        nextGeneration := nextGeneration + 1.
        entry := { previous. nextGeneration }.
        generationsById at: identifier put: nextGeneration.
        publications at: identifier put: entry ].
    entry second ]
]

{ #category : 'private' }
PRCObjectRegistry >> releaseId: identifier [
^ lock critical: [
    (objectsById includesKey: identifier)
        ifTrue: [ self removeIdUnlocked: identifier. true ]
        ifFalse: [ false ] ]
]

{ #category : 'private' }
PRCObjectRegistry >> removeIdUnlocked: identifier [
| object |
object := objectsById removeKey: identifier.
idsByObject removeKey: object ifAbsent: [ ].
lastRenewedById removeKey: identifier.
generationsById removeKey: identifier.
explicitIds remove: identifier ifAbsent: [ ]
]

{ #category : 'private' }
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

{ #category : 'private' }
PRCObjectRegistry >> rollbackPublications: publications [
	"Only roll back if this frame still owns the current generation. Remove a never-published automatic export; preserve explicit exports and previous published generations."
lock critical: [
    publications keysAndValuesDo: [ :identifier :entry |
        (generationsById at: identifier ifAbsent: [ nil ]) = entry second ifTrue: [
            (entry first = 0 and: [ (explicitIds includes: identifier) not ])
                ifTrue: [ self removeIdUnlocked: identifier ]
                ifFalse: [ generationsById at: identifier put: entry first ] ] ] ]
]

{ #category : 'private' }
PRCObjectRegistry >> size [
^ lock critical: [ objectsById size ]
]

{ #category : 'private' }
PRCObjectRegistry >> sweepExpired [
^ lock critical: [
    | now expired |
    now := clock value.
    expired := objectsById keys select: [ :identifier | self expiredId: identifier at: now ].
    expired do: [ :identifier | self removeIdUnlocked: identifier ].
    expired size ]
]
