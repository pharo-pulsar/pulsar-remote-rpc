Class {
	#name : 'PRCRemoteContextInspectorModel',
	#superclass : 'PulsarDebuggerContextInspectorModel',
	#category : 'PulsarRemoteRPC-Client',
	#package : 'PulsarRemoteRPC-Client'
}

{ #category : 'accessing' }
PRCRemoteContextInspectorModel >> allModelInspectorNodes [
	| nodes values |
	values := self context frameValues.
	nodes := OrderedCollection new.
	nodes add: (StInspectorSelfNode hostObject: self context receiver).
	(values at: 'arguments' ifAbsent: [ #() ]) do: [ :each |
		nodes add: (PRCRemoteVariableNode
			name: (each at: 'name') asString
			value: (each at: 'value')
			scope: 'arg') ].
	(values at: 'temporaries' ifAbsent: [ #() ]) do: [ :each |
		(each at: 'available' ifAbsent: [ false ]) ifTrue: [
			nodes add: (PRCRemoteVariableNode
				name: (each at: 'name') asString
				value: (each at: 'value')
				scope: 'temp. var') ] ].
	nodes add: (StInspectorThisContextNode hostObject: self context).
	^ nodes
]
