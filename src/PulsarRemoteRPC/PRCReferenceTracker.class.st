"Weakly observe all received references, including bare references without proxies."
Class {
	#name : #PRCReferenceTracker,
	#superclass : #Object,
	#instVars : [ 'references', 'revokedIds', 'lock' ],
	#category : #'PulsarRemoteRPC-References',
	#package : #PulsarRemoteRPC
}

{ #category : #initialization }
PRCReferenceTracker >> initialize [
	super initialize.
	references := WeakIdentityKeyDictionary new.
	revokedIds := Set new.
	lock := Mutex new
]

{ #category : #tracking }
PRCReferenceTracker >> track: aReference [
	lock critical: [
		(revokedIds includes: aReference identifier) ifFalse: [
			references at: aReference put: aReference identifier ] ]
]

{ #category : #tracking }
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

{ #category : #tracking }
PRCReferenceTracker >> revokeId: anIdentifier [
	lock critical: [ revokedIds add: anIdentifier ]
]

{ #category : #tracking }
PRCReferenceTracker >> isRevokedId: anIdentifier [
	^ lock critical: [ revokedIds includes: anIdentifier ]
]

{ #category : #lifecycle }
PRCReferenceTracker >> clear [
	lock critical: [ references removeAll. revokedIds removeAll ]
]
