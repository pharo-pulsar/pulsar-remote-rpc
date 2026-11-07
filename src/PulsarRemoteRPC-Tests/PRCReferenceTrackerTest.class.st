"
Receiver-side weak alias, generation, explicit revocation, and acknowledged-drop tests. The weak dictionary must not itself keep descriptors alive.
"
Class {
	#name : 'PRCReferenceTrackerTest',
	#superclass : 'TestCase',
	#category : 'PulsarRemoteRPC-Tests',
	#package : 'PulsarRemoteRPC-Tests'
}

{ #category : 'tests' }
PRCReferenceTrackerTest >> testRevocationStopsRenewalAndDropsTombstone [
	| tracker reference |
	tracker := PRCReferenceTracker new.
	reference := PRCReference session: 'session' owner: 'peer' id: 7 metadata: Dictionary new.
	tracker track: reference.
	tracker revokeId: 7.
	self assert: (tracker isRevokedId: 7).
	self assert: tracker liveIds isEmpty.
	reference := nil.
	Smalltalk garbageCollect.
	self assert: tracker liveIds isEmpty.
	self deny: (tracker isRevokedId: 7)
]

{ #category : 'tests' }
PRCReferenceTrackerTest >> testWeakAliasesRenewOnlyWhileOneRemains [
	| tracker first second |
	tracker := PRCReferenceTracker new.
	first := PRCReference session: 'session' owner: 'peer' id: 7 metadata: Dictionary new.
	second := PRCReference session: 'session' owner: 'peer' id: 7 metadata: Dictionary new.
	tracker track: first.
	tracker track: second.
	self assert: tracker liveIds asSet equals: (Set with: 7).
	first := nil.
	Smalltalk garbageCollect.
	self assert: tracker liveIds asSet equals: (Set with: 7).
	second := nil.
	Smalltalk garbageCollect.
	self assert: tracker liveIds isEmpty
]
