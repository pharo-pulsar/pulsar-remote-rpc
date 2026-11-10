Extension { #name : 'PRCRemoteObject' }

{ #category : '*PulsarRemoteRPC-Client' }
PRCRemoteObject >> allInspectorNodes [

	^ super allInspectorNodes 
	"^ connection invoke: self selector: #'allInspectorNodes' arguments: #() timeoutMilliseconds: 3000"
]

{ #category : '*PulsarRemoteRPC-Client' }
PRCRemoteObject >> allModelInspectorNodes [
^ connection invoke: self selector: #'allModelInspectorNodes' arguments: #() timeoutMilliseconds: 3000
]

{ #category : '*PulsarRemoteRPC-Client' }
PRCRemoteObject >> inspectionContexts [
	"Answer contexts built in this image from the locally resolved class."

	^ (PRCInspectionCollector on: self inspectionClass: self prcInspectionClass) collectInspectionContexts
]

{ #category : '*PulsarRemoteRPC-Client' }
PRCRemoteObject >> inspectionMeta: aBuilder [
	"Browse the locally resolved class instead of the remote class object."

	^ aBuilder instantiate: PRCRemoteMetaBrowserPresenter on: self
]

{ #category : '*PulsarRemoteRPC-Client' }
PRCRemoteObject >> inspectionRaw: aBuilder [
	"Render raw state with field nodes built locally for the resolved class."

	^ aBuilder instantiate: PRCRemoteRawInspectionPresenter on: self
]

{ #category : '*PulsarRemoteRPC-Client' }
PRCRemoteObject >> inspectorIconName [
^ connection invoke: self selector: #'inspectorIconName' arguments: #() timeoutMilliseconds: 3000
]

{ #category : '*PulsarRemoteRPC-Client' }
PRCRemoteObject >> inspectorNodes [

	^ super  inspectorNodes
	"^ connection invoke: self selector: #'inspectorNodes' arguments: #() timeoutMilliseconds: 3000"
]

{ #category : '*PulsarRemoteRPC-Client' }
PRCRemoteObject >> inspectorPerform: arg1 [
^ connection invoke: self selector: #'inspectorPerform:' arguments: { arg1 } timeoutMilliseconds: 3000
]

{ #category : '*PulsarRemoteRPC-Client' }
PRCRemoteObject >> inspectorPerform: aSelector with: anObject [
	"Run the locally compiled inspection method with the receiver as target; the remote image only supplies data."

	| method |
	method := self prcInspectionMethodFor: aSelector asSymbol.
	method ifNil: [
			^ connection
				  invoke: self
				  selector: aSelector
				  arguments: { anObject }
				  timeoutMilliseconds: 3000 ].
	^ method valueWithReceiver: self arguments: { anObject }
]

{ #category : '*PulsarRemoteRPC-Client' }
PRCRemoteObject >> stDisplayString [

	^ StObjectPrinter asTruncatedTextFrom: self
]
