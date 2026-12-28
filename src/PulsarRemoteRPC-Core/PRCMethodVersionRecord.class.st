"
I am a source-history version record exchanged between Pulsar and a remote image.

I carry the method metadata and source needed to reconstruct a passive method definition on the client without requiring Ring definitions in the target image.
"
Class {
	#name : 'PRCMethodVersionRecord',
	#superclass : 'Object',
	#instVars : [
		'className',
		'selector',
		'isMeta',
		'protocol',
		'stamp',
		'sourceCode'
	],
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'instance creation' }
PRCMethodVersionRecord class >> className: aClassName selector: aSelector isMeta: aBoolean protocol: aProtocol stamp: aStamp sourceCode: aSourceCode [

	^ self new
		initializeClassName: aClassName
		selector: aSelector
		isMeta: aBoolean
		protocol: aProtocol
		stamp: aStamp
		sourceCode: aSourceCode
]

{ #category : 'accessing' }
PRCMethodVersionRecord >> className [

	^ className
]

{ #category : 'initialization' }
PRCMethodVersionRecord >> initializeClassName: aClassName selector: aSelector isMeta: aBoolean protocol: aProtocol stamp: aStamp sourceCode: aSourceCode [

	className := aClassName.
	selector := aSelector.
	isMeta := aBoolean.
	protocol := aProtocol.
	stamp := aStamp.
	sourceCode := aSourceCode.
	^ self
]

{ #category : 'accessing' }
PRCMethodVersionRecord >> isMeta [

	^ isMeta
]

{ #category : 'accessing' }
PRCMethodVersionRecord >> protocol [

	^ protocol
]

{ #category : 'accessing' }
PRCMethodVersionRecord >> selector [

	^ selector
]

{ #category : 'accessing' }
PRCMethodVersionRecord >> sourceCode [

	^ sourceCode
]

{ #category : 'accessing' }
PRCMethodVersionRecord >> stamp [

	^ stamp
]

{ #category : 'validation' }
PRCMethodVersionRecord >> validate [
	| stringFields |

	stringFields := { className. selector. protocol. stamp. sourceCode }.
	((stringFields allSatisfy: [ :each | each isString ])
		and: [ isMeta == true or: [ isMeta == false ] ])
		ifFalse: [ self error: 'Invalid method-version record' ].
	^ self
]
