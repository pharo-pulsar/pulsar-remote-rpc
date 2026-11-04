"Weakly observes received references and batches generation-checked releases; no network operations run in GC."
Class {
	#name : #PRCReferenceTracker,
	#superclass : #Object,
	#instVars : [ 'references', 'generationsById', 'revokedIds', 'lock' ],
	#category : #'PulsarRemoteRPC-References',
	#package : #PulsarRemoteRPC
}

{ #category : #'private' }
PRCReferenceTracker >> initialize [
super initialize.
references := WeakIdentityKeyDictionary new.
generationsById := Dictionary new.
revokedIds := Set new.
lock := Mutex new
]

{ #category : #'private' }
PRCReferenceTracker >> track: aReference [
lock critical: [
    (revokedIds includes: aReference identifier) ifFalse: [
        references at: aReference put: aReference identifier.
        generationsById at: aReference identifier put:
            (aReference generation max: (generationsById at: aReference identifier ifAbsent: [ 0 ])) ] ]
]

{ #category : #'private' }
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

{ #category : #'private' }
PRCReferenceTracker >> collectedReferences [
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

{ #category : #'private' }
PRCReferenceTracker >> acknowledgeDrops: entries [
lock critical: [
    entries do: [ :entry |
        (generationsById at: entry first ifAbsent: [ nil ]) = entry second
            ifTrue: [ generationsById removeKey: entry first ] ] ]
]

{ #category : #'private' }
PRCReferenceTracker >> revokeId: identifier [
lock critical: [ revokedIds add: identifier.
    generationsById removeKey: identifier ifAbsent: [ ] ]
]

{ #category : #'private' }
PRCReferenceTracker >> isRevokedId: identifier [
^ lock critical: [ revokedIds includes: identifier ]
]

{ #category : #'private' }
PRCReferenceTracker >> clear [
lock critical: [ references removeAll. generationsById removeAll. revokedIds removeAll ]
]
