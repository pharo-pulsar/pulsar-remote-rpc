Extension { #name : 'PRCRemoteObject' }

{ #category : '*PulsarRemoteRPC-Client' }
PRCRemoteObject >> allInspectorNodes [

	^ self prcInspect: [ super allInspectorNodes ] ifDisconnected: [ #() ]
]

{ #category : '*PulsarRemoteRPC-Client' }
PRCRemoteObject >> allModelInspectorNodes [

	^ self prcInspect: [ super allModelInspectorNodes ] ifDisconnected: [ #() ]
]

{ #category : '*PulsarRemoteRPC-Client' }
PRCRemoteObject >> iconName [
	| method |

	method := self prcInspectionClass lookupSelector: #iconName.
	method ifNil: [
		^ connection invoke: self selector: #iconName arguments: #() ].
	^ method valueWithReceiver: self arguments: #()
]

{ #category : '*PulsarRemoteRPC-Client' }
PRCRemoteObject >> inpectionIr: aBuilder [
	"Keep rendering local; compiled-code ir is not a core peer protocol."
	| method |

	method := self prcInspectionClass lookupSelector: #inpectionIr:.
	(method notNil and: [ method methodClass == CompiledCode ]) ifTrue: [
		^ self sourceNode ir inspectorPerform: #inpectionIr: with: aBuilder ].
	^ self prcPerformMirrorInspection: #inpectionIr: with: aBuilder
]

{ #category : '*PulsarRemoteRPC-Client' }
PRCRemoteObject >> inspectionAST: aBuilder [

	^ self prcPerformMirrorInspection: #inspectionAST: with: aBuilder
]

{ #category : '*PulsarRemoteRPC-Client' }
PRCRemoteObject >> inspectionContexts [
	"Collect the inspector panels from the local mirror class; the collector asks this proxy which behavior it mirrors."
	^ self prcInspectionCollector collectInspectionContexts
]

{ #category : '*PulsarRemoteRPC-Client' }
PRCRemoteObject >> inspectionMeta: aBuilder [
	"Browse the locally resolved class instead of the remote class object."

	^ aBuilder instantiate: PRCRemoteMetaBrowserPresenter on: self
]

{ #category : '*PulsarRemoteRPC-Client' }
PRCRemoteObject >> inspectionPragmasContext: aContext [

	aContext active: self pragmas notEmpty
]

{ #category : '*PulsarRemoteRPC-Client' }
PRCRemoteObject >> inspectionRaw: aBuilder [
	"Render raw state with field nodes built locally for the resolved class."

	^ aBuilder instantiate: PRCRemoteRawInspectionPresenter on: self
]

{ #category : '*PulsarRemoteRPC-Client' }
PRCRemoteObject >> inspectorIconName [

	^ self prcInspect: [
		self prcInspectionClass systemIconName
	] ifDisconnected: [ self prcLocalInspectorIconName ]
]

{ #category : '*PulsarRemoteRPC-Client' }
PRCRemoteObject >> inspectorNodes [

	^ self prcInspect: [ super inspectorNodes ] ifDisconnected: [ #() ]
]

{ #category : '*PulsarRemoteRPC-Client' }
PRCRemoteObject >> inspectorPerform: arg1 [

	^ connection invoke: self selector: #inspectorPerform: arguments: { arg1 }
]

{ #category : '*PulsarRemoteRPC-Client' }
PRCRemoteObject >> inspectorPerform: aSelector with: anObject [
	"Run the locally compiled inspection method with the receiver as target; the remote image only supplies data."

	| method |
	method := self prcInspectionMethodFor: aSelector asSymbol.
	method ifNil: [ ^ connection invoke: self selector: aSelector arguments: { anObject } ].
	^ method valueWithReceiver: self arguments: { anObject }
]

{ #category : '*PulsarRemoteRPC-Client' }
PRCRemoteObject >> prcLocalInspectorIconName [
	| localClass kind |

	kind := self prcRemoteKind.
	kind = 'metaclass' ifTrue: [ ^ Metaclass systemIconName ].
	localClass := PRCInspectionResolver classNamedOrNil: self prcRemoteClassName.
	localClass ifNil: [ ^ nil ].
	kind = 'class' ifTrue: [ localClass := localClass class ].
	^ localClass systemIconName
]

{ #category : '*PulsarRemoteRPC-Client' }
PRCRemoteObject >> prcPerformMirrorInspection: selectorSymbol with: presenterBuilder [
	"Run the mirror renderer without selecting this proxy's bridge again."
	| method |

	method := self prcInspectionClass lookupSelector: selectorSymbol.
	method ifNil: [
		Error signal: 'No local inspection method for ' , selectorSymbol asString ].
	^ method valueWithReceiver: self arguments: { presenterBuilder }
]

{ #category : '*PulsarRemoteRPC-Client' }
PRCRemoteObject >> stDisplayString [
	"Debugger and inspector labels must remain safe after disconnection."
	
	^ (connection isNotNil and: [ connection isRunning ])
	  	ifTrue: [ StObjectPrinter asTruncatedTextFrom: self ]
		ifFalse: [ self prcLocalPrintString ]
]
