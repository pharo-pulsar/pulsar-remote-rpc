"
A test-only image-save service whose snapshot hook never writes an image. It simulates success, failure and resumed-image continuations while exercising real listener shutdown and reconnection in a same-image loopback fixture.
"
Class {
	#name : 'PRCImageSaveTestService',
	#superclass : 'PRCImageSaveService',
	#instVars : [
		'snapshotAction',
		'snapshotCount',
		'snapshotHealth',
		'socketCountOverride'
	],
	#category : 'PulsarRemoteRPC-Tests',
	#package : 'PulsarRemoteRPC-Tests'
}

{ #category : 'initialization' }
PRCImageSaveTestService >> initialize [

	super initialize.
	snapshotCount := 0.
	snapshotAction := [ #saved ]
]

{ #category : 'testing' }
PRCImageSaveTestService >> liveSocketCount [

	socketCountOverride ifNotNil: [ ^ socketCountOverride ].
	^ (PRCSystemHealth report at: 'servers') = 0 ifTrue: [ 0 ] ifFalse: [ 2 ]
]

{ #category : 'testing' }
PRCImageSaveTestService >> rpcResourcesAreExclusive [

	^ true
]

{ #category : 'testing' }
PRCImageSaveTestService >> simulateSocketCount: anInteger [

	socketCountOverride := anInteger
]

{ #category : 'testing' }
PRCImageSaveTestService >> snapshotAction: aBlock [

	snapshotAction := aBlock
]

{ #category : 'testing' }
PRCImageSaveTestService >> snapshotCount [

	^ snapshotCount
]

{ #category : 'testing' }
PRCImageSaveTestService >> snapshotHealth [

	^ snapshotHealth
]

{ #category : 'saving' }
PRCImageSaveTestService >> takeSnapshot [

	snapshotCount := snapshotCount + 1.
	snapshotHealth := PRCSystemHealth report.
	^ snapshotAction value
]
