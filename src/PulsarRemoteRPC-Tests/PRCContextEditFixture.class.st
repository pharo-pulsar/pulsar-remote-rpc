Class {
	#name : 'PRCContextEditFixture',
	#superclass : 'Object',
	#category : 'PulsarRemoteRPC-Tests',
	#package : 'PulsarRemoteRPC-Tests'
}

{ #category : 'editing fixtures' }
PRCContextEditFixture class >> editClassValue [

	^ 1 / 0
]

{ #category : 'editing fixtures' }
PRCContextEditFixture >> editBlockValue [

	^ [ 1 / 0 ] value
]

{ #category : 'editing fixtures' }
PRCContextEditFixture >> editValue [

	^ 1 / 0
]
