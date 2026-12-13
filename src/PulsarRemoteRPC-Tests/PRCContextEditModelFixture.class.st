Class {
	#name : 'PRCContextEditModelFixture',
	#superclass : 'PRCRemoteContextModel',
	#instVars : [
		'compilationNotifier'
	],
	#category : 'PulsarRemoteRPC-Tests',
	#package : 'PulsarRemoteRPC-Tests'
}

{ #category : 'testing' }
PRCContextEditModelFixture >> compilationNotifier: aNotifier [

	compilationNotifier := aNotifier
]

{ #category : 'accessing' }
PRCContextEditModelFixture >> newMethodInteractionModel [

	^ compilationNotifier
]
