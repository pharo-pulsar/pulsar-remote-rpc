Class {
	#name : 'PRCRemoteDebugger',
	#superclass : 'PulsarDebugger',
	#category : 'PulsarRemoteRPC-Client',
	#package : 'PulsarRemoteRPC-Client'
}

{ #category : 'accessing' }
PRCRemoteDebugger >> eventModelSelected: anAnnouncement [
	| selectedModel |
	selectedModel := anAnnouncement value.
	selectedModel includesClassModel ifFalse: [ ^ self ].
	selectedModel isContextModel ifFalse: [ ^ self ].
	contextEditor ifNil: [
		contextEditor := self addPresenterClass: PRCRemoteContextEditor ].
	contextEditor model: selectedModel.
	debugToolbarPresenter updatePresenter
]

{ #category : 'accessing' }
PRCRemoteDebugger >> initializeDefaultWorkspace [
	stackView := self addPresenterClass: PRCRemoteContextStackPresenter.
	self addPresenterClass: PulsarDebuggerReceiverInspector.
	self addPresenterClass: PRCRemoteContextInspectorPresenter
]

{ #category : 'accessing' }
PRCRemoteDebugger >> session: aDebugSession [
	self model: (PRCRemoteDebuggerModel
		newEnvironment: PvEnvironmentModel onSystem
		entity: aDebugSession).
	^ self
]
