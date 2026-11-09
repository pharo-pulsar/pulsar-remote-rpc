"
Target object used to check ordinary proxy sends, initialization, identity, local argument return, and block callbacks without relying on platform class behavior.
"
Class {
	#name : 'PRCObjectFixture',
	#superclass : 'Object',
	#instVars : [
		'initializationCount',
		'stored'
	],
	#category : 'PulsarRemoteRPC-Tests',
	#package : 'PulsarRemoteRPC-Tests'
}

{ #category : 'private' }
PRCObjectFixture >> adder [
^ [ :number | number + 1 ]
]

{ #category : 'private' }
PRCObjectFixture >> connection [
^ #targetConnection
]

{ #category : 'private' }
PRCObjectFixture >> echo: anObject [
^ anObject
]

{ #category : 'private' }
PRCObjectFixture >> evaluate: aBlock [
^ aBlock value: self
]

{ #category : 'private' }
PRCObjectFixture >> firstMatchIn: aCollection [
aCollection do: [ :each | each = stored ifTrue: [ ^ each ] ].
^ nil
]

{ #category : 'private' }
PRCObjectFixture >> firstOf: anObject [
^ anObject first
]

{ #category : 'private' }
PRCObjectFixture >> initializationCount [
^ initializationCount
]

{ #category : 'private' }
PRCObjectFixture >> initialize [
super initialize. initializationCount := (initializationCount ifNil: [ 0 ]) + 1
]

{ #category : 'private' }
PRCObjectFixture >> metadata [
^ #targetMetadata
]

{ #category : 'private' }
PRCObjectFixture >> reference [
^ #targetReference
]

{ #category : 'private' }
PRCObjectFixture >> release [
^ #targetRelease
]

{ #category : 'private' }
PRCObjectFixture >> send: selector withArguments: arguments timeoutMilliseconds: milliseconds [
^ #targetSend
]

{ #category : 'private' }
PRCObjectFixture >> stored [
^ stored
]

{ #category : 'private' }
PRCObjectFixture >> stored: anObject [
stored := anObject
]
