"An object identity scoped to one live RPC session. This is not a proxy yet."
Class {
	#name : #PRCReference,
	#superclass : #Object,
	#instVars : [ 'sessionId', 'ownerId', 'identifier', 'metadata' ],
	#category : #'PulsarRemoteRPC-References',
	#package : #PulsarRemoteRPC
}

{ #category : #'instance creation' }
PRCReference class >> session: aSessionId owner: anOwnerId id: anInteger metadata: aDictionary [
	^ self new
		initializeSession: aSessionId owner: anOwnerId id: anInteger metadata: aDictionary
]

{ #category : #initialization }
PRCReference >> initializeSession: aSessionId owner: anOwnerId id: anInteger metadata: aDictionary [
	sessionId := aSessionId.
	ownerId := anOwnerId.
	identifier := anInteger.
	metadata := aDictionary copy.
	^ self
]

{ #category : #accessing }
PRCReference >> sessionId [ ^ sessionId ]

{ #category : #accessing }
PRCReference >> ownerId [ ^ ownerId ]

{ #category : #accessing }
PRCReference >> identifier [ ^ identifier ]

{ #category : #accessing }
PRCReference >> metadata [ ^ metadata copy ]

{ #category : #encoding }
PRCReference >> asWireValue [
	^ Dictionary newFrom: {
		'$prc' -> 'ref'. 'session' -> sessionId. 'owner' -> ownerId.
		'id' -> identifier. 'meta' -> metadata }
]

{ #category : #comparing }
PRCReference >> = another [
	^ (another isKindOf: PRCReference)
		and: [ sessionId = another sessionId
			and: [ ownerId = another ownerId and: [ identifier = another identifier ] ] ]
]

{ #category : #comparing }
PRCReference >> hash [
	^ (sessionId hash bitXor: ownerId hash) bitXor: identifier hash
]
