Class {
	#name : 'PRCRemoteContextInspectorPresenter',
	#superclass : 'PulsarDebuggerContextInspector',
	#category : 'PulsarRemoteRPC-Client',
	#package : 'PulsarRemoteRPC-Client'
}

{ #category : 'accessing' }
PRCRemoteContextInspectorPresenter >> inspectorModelOf: aContextModel [
	^ PRCRemoteContextInspectorModel on: aContextModel entity
]
