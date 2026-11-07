"
Track remote-owned reference descriptors without keeping them alive. Weak keys allow the local GC to discard descriptors when no proxy or bare descriptor still uses an ID. Live aliases share an ID and the latest observed publication generation. Collected IDs are sent to the owner in Object.drop batches; only acknowledged generations are removed locally, so failed calls can be retried and a stale drop cannot revoke a republished object.

Explicit revocation marks an ID unusable even if other aliases survive. Normal application cleanup drops its last local proxy and lets background maintenance flush. Neither GC nor this tracker runs network traffic from a finalizer. Session close clears the tracker. Cycles that span images need explicit cancellation or a separate distributed cycle strategy.
"
Class {
	#name : 'PRCReferenceTracker',
	#superclass : 'Object',
	#instVars : [
		'references',
		'generationsById',
		'revokedIds',
		'lock'
	],
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'private' }
PRCReferenceTracker >> acknowledgeDrops: entries [
	"Only clear a locally recorded generation if it still matches the acknowledged drop. A newer publication may have arrived while the batch was in flight."
lock critical: [
    entries do: [ :entry |
        (generationsById at: entry first ifAbsent: [ nil ]) = entry second
            ifTrue: [ generationsById removeKey: entry first ] ] ]
]

{ #category : 'private' }
PRCReferenceTracker >> clear [
lock critical: [ references removeAll. generationsById removeAll. revokedIds removeAll ]
]

{ #category : 'private' }
PRCReferenceTracker >> collectedReferences [
	"An ID is collectible only when no weak descriptor key remains and it has not been explicitly revoked. Return the latest generation so the owner can reject an outdated drop."
^ lock critical: [
    | present collected |
    present := Set new.
    references keysAndValuesDo: [ :reference :identifier | present add: identifier ].
    collected := OrderedCollection new.
    generationsById keysAndValuesDo: [ :identifier :generation |
        ((present includes: identifier) or: [ revokedIds includes: identifier ])
            ifFalse: [ collected add: { identifier. generation } ] ].
    collected asArray ]
]

{ #category : 'private' }
PRCReferenceTracker >> initialize [
super initialize.
references := WeakIdentityKeyDictionary new.
generationsById := Dictionary new.
revokedIds := Set new.
lock := Mutex new
]

{ #category : 'private' }
PRCReferenceTracker >> isRevokedId: identifier [
^ lock critical: [ revokedIds includes: identifier ]
]

{ #category : 'private' }
PRCReferenceTracker >> liveIds [
^ lock critical: [
    | present live |
    present := Set new.
    live := Set new.
    references keysAndValuesDo: [ :reference :identifier |
        present add: identifier.
        (revokedIds includes: identifier) ifFalse: [ live add: identifier ] ].
    revokedIds := revokedIds select: [ :identifier | present includes: identifier ].
    live asArray ]
]

{ #category : 'private' }
PRCReferenceTracker >> revokeId: identifier [
lock critical: [ revokedIds add: identifier.
    generationsById removeKey: identifier ifAbsent: [ ] ]
]

{ #category : 'private' }
PRCReferenceTracker >> track: aReference [
	"Retain only the ID and greatest publication generation strongly. Weak descriptor keys preserve liveness across multiple aliases without rooting a proxy."
lock critical: [
    (revokedIds includes: aReference identifier) ifFalse: [
        references at: aReference put: aReference identifier.
        generationsById at: aReference identifier put:
            (aReference generation max: (generationsById at: aReference identifier ifAbsent: [ 0 ])) ] ]
]
