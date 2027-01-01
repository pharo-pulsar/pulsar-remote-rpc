"
A portable command fixture covering target execution, helper methods, clean blocks, fresh instances, results and errors.
"
Class {
	#name : 'PRCCommandFixture',
	#superclass : 'PRCRemoteCommand',
	#instVars : [
		'counter'
	],
	#category : 'PulsarRemoteRPC-Tests',
	#package : 'PulsarRemoteRPC-Tests'
}

{ #category : 'testing' }
PRCCommandFixture class >> ownAnswer [

	^ 73
]

{ #category : 'execution' }
PRCCommandFixture >> execute [

	inputs first = #sum ifTrue: [ ^ self sumInputs ].
	inputs first = #clean ifTrue: [ ^ (#(1 2 3) collect: [ :each | each + 1 ]) sum ].
	inputs first = #identity ifTrue: [ ^ inputs second ].
	inputs first = #new ifTrue: [ ^ OrderedCollection with: inputs second ].
	inputs first = #nil ifTrue: [ ^ nil ].
	(#(fail bulkFail interactiveFail) includes: inputs first) ifTrue: [
		self error: 'Expected command failure' ].
	inputs first = #increment ifTrue: [
		counter := (counter ifNil: [ 0 ]) + 1.
		^ counter ].
	inputs first = #location ifTrue: [ ^ Smalltalk imagePath ].
	^ self
]

{ #category : 'private' }
PRCCommandFixture >> executionLane [

	inputs first = #bulkFail ifTrue: [ ^ 'bulk' ].
	inputs first = #interactiveFail ifTrue: [ ^ 'interactive' ].
	^ nil
]

{ #category : 'testing' }
PRCCommandFixture >> ownAnswer [

	^ 73
]

{ #category : 'testing' }
PRCCommandFixture >> ownClass [

	^ PRCCommandFixture
]

{ #category : 'testing' }
PRCCommandFixture >> ownClassFromBlock [

	^ [ PRCCommandFixture ] value
]

{ #category : 'private' }
PRCCommandFixture >> sumInputs [

	^ inputs second + inputs third
]
