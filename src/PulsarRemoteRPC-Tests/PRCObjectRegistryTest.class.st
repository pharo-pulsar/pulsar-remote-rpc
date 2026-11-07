"
Owner-side identity, publication generation, rollback, explicit export, stale drop, and optional lease tests. No socket is needed to check registry retention rules.
"
Class {
	#name : 'PRCObjectRegistryTest',
	#superclass : 'TestCase',
	#category : 'PulsarRemoteRPC-Tests',
	#package : 'PulsarRemoteRPC-Tests'
}

{ #category : 'tests' }
PRCObjectRegistryTest >> testLookupRenewsAndExpiredIdCannotBeRevived [
	| registry now object identifier reply |
	now := 1000.
	registry := PRCObjectRegistry new.
	registry clock: [ now ].
	registry leaseMilliseconds: 100.
	object := Object new.
	identifier := registry idFor: object.
	now := 1099.
	self assert: (registry objectAt: identifier) identicalTo: object.
	now := 1198.
	reply := registry renewIds: { identifier }.
	self assert: (reply at: 'renewed') equals: 1.
	now := 1298.
	reply := registry renewIds: { identifier }.
	self assert: (reply at: 'missing') equals: { identifier }.
	self assert: registry size equals: 0.
	self should: [ registry objectAt: identifier ] raise: Error.
	self assert: (registry idFor: object) equals: identifier + 1
]

{ #category : 'tests' }
PRCObjectRegistryTest >> testRollbackAllowsRetryOfOlderDrop [
| registry identifier first second generation |
registry := PRCObjectRegistry new.
identifier := registry automaticIdFor: Object new.
first := Dictionary new.
generation := registry publishId: identifier into: first.
second := Dictionary new.
registry publishId: identifier into: second.
self assert: (registry dropReferences: { { identifier. generation } }) isEmpty.
registry rollbackPublications: second.
self assert: (registry dropReferences: { { identifier. generation } }) size equals: 1.
self assert: registry size equals: 0
]

{ #category : 'tests' }
PRCObjectRegistryTest >> testSweepAndReleaseRemoveStrongEntries [
	| registry now first second firstId secondId reply |
	now := 1000.
	registry := PRCObjectRegistry new.
	registry clock: [ now ].
	registry leaseMilliseconds: 100.
	first := Object new.
	second := Object new.
	firstId := registry idFor: first.
	secondId := registry idFor: second.
	now := 1050.
	reply := registry renewIds: { firstId }.
	self assert: (reply at: 'renewed') equals: 1.
	now := 1100.
	self assert: registry sweepExpired equals: 1.
	self assert: registry size equals: 1.
	self assert: (registry objectAt: firstId) identicalTo: first.
	self deny: (registry releaseId: secondId).
	self assert: (registry releaseId: firstId).
	self assert: registry size equals: 0.
	self assert: ((registry renewIds: { firstId }) at: 'missing') equals: { firstId }
]
