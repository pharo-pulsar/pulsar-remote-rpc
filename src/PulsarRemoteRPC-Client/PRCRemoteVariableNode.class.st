Class {
	#name : 'PRCRemoteVariableNode',
	#superclass : 'StInspectorNode',
	#instVars : [
		'variableName',
		'variableValue',
		'variableScope'
	],
	#category : 'PulsarRemoteRPC-Client',
	#package : 'PulsarRemoteRPC-Client'
}

{ #category : 'instance creation' }
PRCRemoteVariableNode class >> name: aName value: aValue scope: aScope [
	^ self new
		variableName: aName;
		variableValue: aValue;
		variableScope: aScope;
		yourself
]

{ #category : 'accessing' }
PRCRemoteVariableNode >> children [
	^ [ self value inspectorNodes ] on: Error do: [ :ignored | #() ]
]

{ #category : 'accessing' }
PRCRemoteVariableNode >> key [
	^ variableName
]

{ #category : 'accessing' }
PRCRemoteVariableNode >> rawValue [
	^ variableValue
]

{ #category : 'accessing' }
PRCRemoteVariableNode >> variableName: aString [
	variableName := aString
]

{ #category : 'accessing' }
PRCRemoteVariableNode >> variableScope: aString [
	variableScope := aString
]

{ #category : 'accessing' }
PRCRemoteVariableNode >> variableTag [
	^ variableScope
]

{ #category : 'accessing' }
PRCRemoteVariableNode >> variableValue: anObject [
	variableValue := anObject
]
