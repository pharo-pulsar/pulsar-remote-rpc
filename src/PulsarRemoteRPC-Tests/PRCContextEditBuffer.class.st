Class {
	#name : 'PRCContextEditBuffer',
	#superclass : 'Object',
	#instVars : [
		'text',
		'interactionModel',
		'decorationsRemoved'
	],
	#category : 'PulsarRemoteRPC-Tests',
	#package : 'PulsarRemoteRPC-Tests'
}

{ #category : 'accessing' }
PRCContextEditBuffer >> decorationsRemoved [

	^ decorationsRemoved
]

{ #category : 'initialization' }
PRCContextEditBuffer >> initialize [

	super initialize.
	text := ''.
	decorationsRemoved := false
]

{ #category : 'accessing' }
PRCContextEditBuffer >> interactionModel [

	^ interactionModel
]

{ #category : 'accessing' }
PRCContextEditBuffer >> interactionModel: aModel [

	interactionModel := aModel
]

{ #category : 'accessing' }
PRCContextEditBuffer >> removeAllTextSegmentDecorations [

	decorationsRemoved := true
]

{ #category : 'accessing' }
PRCContextEditBuffer >> text [

	^ text
]

{ #category : 'accessing' }
PRCContextEditBuffer >> text: aString [

	text := aString
]
