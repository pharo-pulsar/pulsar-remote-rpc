Class {
	#name : 'PRCRemoteDebugger',
	#superclass : 'PulsarDebugger',
	#category : 'PulsarRemoteRPC-Client',
	#package : 'PulsarRemoteRPC-Client'
}

{ #category : 'private' }
PRCRemoteDebugger >> closeIfSessionEnded [

	(self model isNil or: [ self model entity isLive ]) ifTrue: [ ^ self ].
	self model entity unsubscribe: self.
	self isOpen ifTrue: [ self close ]
]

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

{ #category : 'events' }
PRCRemoteDebugger >> eventRemoteSessionEnded: anAnnouncement [

	self application defer: [
		(self model notNil and: [ self model entity == anAnnouncement session ])
			ifTrue: [ self closeIfSessionEnded ] ]
]

{ #category : 'accessing' }
PRCRemoteDebugger >> initializeDefaultWorkspace [
	stackView := self addPresenterClass: PRCRemoteContextStackPresenter.
	self addPresenterClass: PulsarDebuggerReceiverInspector.
	self addPresenterClass: PRCRemoteContextInspectorPresenter
]

{ #category : 'showing' }
PRCRemoteDebugger >> open [
	"Recheck after opening: an earlier end event may have found no window."
	| window |

	self model entity isLive ifFalse: [ ^ nil ].
	window := super open.
	self closeIfSessionEnded.
	^ window
]

{ #category : 'accessing' }
PRCRemoteDebugger >> session: aDebugSession [

	self model ifNotNil: [ :previous | previous entity unsubscribe: self ].
	aDebugSession
		when: PRCRemoteDebugSessionEnded
		send: #eventRemoteSessionEnded:
		to: self.
	self model: (PRCRemoteDebuggerModel
		newEnvironment: PvEnvironmentModel onSystem
		entity: aDebugSession).
	self closeIfSessionEnded.
	^ self
]

{ #category : 'events' }
PRCRemoteDebugger >> windowClosed [

	self model ifNotNil: [ :model | model entity unsubscribe: self ].
	super windowClosed
]
