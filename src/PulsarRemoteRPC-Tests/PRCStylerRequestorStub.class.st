"
A minimal Spec code requestor (compiler + behavior) used to exercise GtkTextStyleVisitor without building a real code presenter.
"
Class {
	#name : 'PRCStylerRequestorStub',
	#superclass : 'Object',
	#instVars : [
		'behavior'
	],
	#category : 'PulsarRemoteRPC-Tests',
	#package : 'PulsarRemoteRPC-Tests'
}

{ #category : 'accessing' }
PRCStylerRequestorStub >> behavior [ ^ behavior
]

{ #category : 'accessing' }
PRCStylerRequestorStub >> behavior: anObject [ behavior := anObject
]

{ #category : 'accessing' }
PRCStylerRequestorStub >> compiler [ ^ OpalCompiler new
]
