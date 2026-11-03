"An explicit remote-send facade for a leased reference owned by the other image."
Class {
	#name : #PRCRemoteObject,
	#superclass : #Object,
	#instVars : [ 'connection', 'reference', 'released' ],
	#category : #'PulsarRemoteRPC-References',
	#package : #PulsarRemoteRPC
}

{ #category : #'instance creation' }
PRCRemoteObject class >> on: aConnection reference: aReference [
	^ self new initializeOn: aConnection reference: aReference
]

{ #category : #initialization }
PRCRemoteObject >> initializeOn: aConnection reference: aReference [
	connection := aConnection.
	reference := aReference.
	released := false.
	^ self
]

{ #category : #accessing }
PRCRemoteObject >> reference [ ^ reference ]

{ #category : #accessing }
PRCRemoteObject >> connection [ ^ connection ]

{ #category : #accessing }
PRCRemoteObject >> metadata [ ^ reference metadata ]

{ #category : #accessing }
PRCRemoteObject >> asRemoteCollection [
	^ connection collectionFor: reference
]

{ #category : #invocation }
PRCRemoteObject >> send: selector withArguments: arguments timeoutMilliseconds: milliseconds [
	| parameters result |
	released ifTrue: [ self error: 'Remote object reference was released' ].
	connection validateRemoteReference: reference.
	parameters := Dictionary newFrom: {
		'session' -> reference sessionId. 'owner' -> reference ownerId.
		'target' -> reference identifier. 'selector' -> selector asString.
		'arguments' -> arguments }.
	result := connection call: 'Object.invoke' with: parameters timeoutMilliseconds: milliseconds.
	^ (result isKindOf: PRCReference)
		ifTrue: [ connection proxyFor: result ]
		ifFalse: [ result ]
]

{ #category : #lifecycle }
PRCRemoteObject >> release [
	| didRelease |
	released ifTrue: [ ^ false ].
	didRelease := connection release: reference timeoutMilliseconds: 3000.
	released := true.
	^ didRelease
]

{ #category : #comparing }
PRCRemoteObject >> = another [
	^ (another isKindOf: PRCRemoteObject)
		and: [ connection == another connection and: [ reference = another reference ] ]
]

{ #category : #comparing }
PRCRemoteObject >> hash [
	^ connection identityHash bitXor: reference hash
]

{ #category : #printing }
PRCRemoteObject >> printOn: aStream [
	aStream nextPutAll: 'remote ';
		nextPutAll: (reference metadata at: 'className' ifAbsent: [ 'Object' ]);
		nextPutAll: ' #'; print: reference identifier
]
