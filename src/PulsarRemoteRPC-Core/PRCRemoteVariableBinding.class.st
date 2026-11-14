Class {
	#name : 'PRCRemoteVariableBinding',
	#superclass : 'LiteralVariable',
	#instVars : [
		'style'
	],
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'accessing' }
PRCRemoteVariableBinding class >> key: aKey value: anObject style: aStyle [
	^ self basicNew
		key: aKey value: anObject;
		style: aStyle;
		yourself
]

{ #category : 'accessing' }
PRCRemoteVariableBinding >> isClassVariable [
	^ style = #classVar
]

{ #category : 'accessing' }
PRCRemoteVariableBinding >> isGlobalVariable [
	^ style = #globalVar
]

{ #category : 'accessing' }
PRCRemoteVariableBinding >> isInstanceVariable [
	^ false
]

{ #category : 'accessing' }
PRCRemoteVariableBinding >> isLiteralVariable [
	^ true
]

{ #category : 'accessing' }
PRCRemoteVariableBinding >> isPoolVariable [
	^ style = #poolConstant
]

{ #category : 'accessing' }
PRCRemoteVariableBinding >> isVariableBinding [
	^ true
]

{ #category : 'accessing' }
PRCRemoteVariableBinding >> style [
	^ style
]

{ #category : 'accessing' }
PRCRemoteVariableBinding >> style: aSymbol [
	style := aSymbol
]

{ #category : 'accessing' }
PRCRemoteVariableBinding >> styleNameIn: aVariableNode [
	^ style
]
