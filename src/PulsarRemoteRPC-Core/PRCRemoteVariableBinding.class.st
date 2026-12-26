"
I carry the locally known kind and style of a peer variable. My originating remote class resolves its actual binding when a caller requests its value or using methods. Kind and style queries remain local; semantic analysis may request real values to determine writability. Unattached instances retain ordinary local literal-variable behavior.
"
Class {
	#name : 'PRCRemoteVariableBinding',
	#superclass : 'LiteralVariable',
	#instVars : [
		'style',
		'remoteClass'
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

	^ style = #classVar or: [ self isPoolVariable ]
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
PRCRemoteVariableBinding >> owningClass [

	^ remoteClass
]

{ #category : 'private' }
PRCRemoteVariableBinding >> remoteBinding [
	"Bypass the class facade's styling lookup to resolve the actual peer binding."

	^ remoteClass prcConnection
		invoke: remoteClass
		selector: #lookupVar:
		arguments: { self key }
]

{ #category : 'accessing' }
PRCRemoteVariableBinding >> remoteClass: aClass [

	remoteClass := aClass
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

{ #category : 'queries' }
PRCRemoteVariableBinding >> usingMethods [

	remoteClass ifNil: [ ^ super usingMethods ].
	^ self remoteBinding usingMethods
]

{ #category : 'accessing' }
PRCRemoteVariableBinding >> value [

	remoteClass ifNil: [ ^ super value ].
	^ self remoteBinding value
]
