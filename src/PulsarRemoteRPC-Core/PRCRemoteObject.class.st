"
Canonical local representative of one object owned by the other image. Ordinary Smalltalk messages are forwarded through Object.invoke. Inherited selectors that would otherwise execute locally are explicitly forwarded; VM identity, nil-control and error-handling selectors stay local. The class inherits ProtoObject to minimize accidental local Object behavior.

Target image:
    PRCServer new startOnPort: 9000.

Client image:
    remote := PRCConnection connectTo: '127.0.0.1' port: 9000 dispatcher: PRCDispatcher new.
    globals := remote environment.
    array := (globals at: #OrderedCollection) new.
    array add: 42.
    array class == (globals at: #OrderedCollection).

Use remote referenceFor: array for its descriptor, remote release: array timeoutMilliseconds: 3000 for explicit revocation, and remote invoke: array selector: #size arguments: #() timeoutMilliseconds: 3000 for selector collisions. Do not use explicit release when closing a view that shares this proxy with other callers. The connection weakly caches canonical proxies and keeps no proxy alive just for identity.
Instance-side selectors are part of the proxied object protocol unless prefixed with prc: forwarded messages, local emulations and guards keep the plain selector; prc selectors are proxy infrastructure (connection, reference, paging, catalog, mirrors) and must never shadow a message the proxied object could implement. Class>>proxyProtocolSelectors lists the plain ones and PRCObjectProxyTest enforces the policy.
"
Class {
	#name : 'PRCRemoteObject',
	#superclass : 'ProtoObject',
	#instVars : [
		'connection',
		'reference'
	],
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'testing' }
PRCRemoteObject class >> isProxy: anObject [
	"Answer whether anObject is a proxy of this class or of a specialization, without triggering message forwarding."
	| class |
	class := self localClassOf: anObject.
	^ class == self or: [ class withAllSuperclasses includes: self ]
]

{ #category : 'private' }
PRCRemoteObject class >> localClassOf: anObject [
^ (ProtoObject >> #class) valueWithReceiver: anObject arguments: #()
]

{ #category : 'private' }
PRCRemoteObject class >> localInheritedSelectors [
^ #(== ~~ identityHash basicIdentityHash isNil ifNil: ifNil:ifNotNil:
    ifNotNil: ifNotNil:ifNil: doesNotUnderstand: cannotInterpret:
    mustBeBoolean mustBeBooleanHandler mustBeBooleanIn:
    modificationForbiddenFor:index:value: modificationForbiddenFor:value:
    primitiveFail primitiveFailed primitiveFailed:)
]

{ #category : 'private' }
PRCRemoteObject class >> on: aConnection reference: aReference [
^ self basicNew prcInitializeOn: aConnection reference: aReference
]

{ #category : 'accessing' }
PRCRemoteObject class >> proxyProtocolSelectors [
	"Answer the selectors that intentionally belong to the proxy protocol: forwarded messages, local emulations of the proxied behavior, and guards required by local tools. Every other instance-side selector must be prc-prefixed so it never shadows a message the proxied object could implement."
	^ #(#allInspectorNodes #allModelInspectorNodes #allSelectorsToTestInMethodFinder #become: #becomeForward: #becomeForward:copyHash: #class #doesNotUnderstand: #evaluatorInitialText: #executeMethod: #flag: #fuelPointsTo: #initialize #insIsEqual: #inpectionIr: #inspectionAST: #inspectionContexts #inspectionMeta: #inspectionPragmasContext: #inspectionRaw: #iconName #inspectorIconName #inspectorNodes #inspectorPerform: #inspectorPerform:with: #instVarNamed: #instVarsInclude: #isImmediateObject #metaLinkOptions #nextInstance #nextObject #nonAnonymousClass #pointersTo #pointersToAmong: #pointersToExcept: #pointersToExcept:among: #pointsTo: #printOn: #printString #rFwithArgs:executeMethod: #rfIsEqual: #stDisplayString #tryPrimitive:withArgs: #withArgs:executeMethod:)
]

{ #category : 'inspector' }
PRCRemoteObject >> allSelectorsToTestInMethodFinder [

	^ self prcInspect: [
		connection invoke: self selector: #allSelectorsToTestInMethodFinder arguments: #()
	] ifDisconnected: [ #() ]
]

{ #category : 'inherited forwarding' }
PRCRemoteObject >> become: anObject [

	^ connection invoke: self selector: #become: arguments: { anObject }
]

{ #category : 'inherited forwarding' }
PRCRemoteObject >> becomeForward: anObject [

	^ connection invoke: self selector: #becomeForward: arguments: { anObject }
]

{ #category : 'inherited forwarding' }
PRCRemoteObject >> becomeForward: anObject copyHash: otherObject [

	^ connection invoke: self selector: #becomeForward:copyHash: arguments: {
			  anObject.
			  otherObject }
]

{ #category : 'class membership' }
PRCRemoteObject >> class [
	| facade |

	^ self prcInspect: [
		facade := (reference metadata at: 'anonymousClass' ifAbsent: [ false ])
			ifTrue: [ connection invoke: self selector: #class arguments: #() ]
			ifFalse: [ connection
				remoteClassNamed: self prcRemoteClassName
				ifAbsent: [ connection invoke: self selector: #class arguments: #() ] ].
		connection prefetchCatalogFor: facade.
		facade
	] ifDisconnected: [ self prcLocalClass ]
]

{ #category : 'message forwarding' }
PRCRemoteObject >> doesNotUnderstand: aMessage [
	"Forward ordinary selectors. Explicit inherited forwarding methods handle selectors 
	 that would otherwise be implemented by ProtoObject."
	^ connection invoke: self selector: aMessage selector arguments: aMessage arguments
]

{ #category : 'inspections' }
PRCRemoteObject >> evaluatorInitialText: aPresenter [
	"Compose the evaluator text locally; the peer only owns data, never UI state."
	^ '{1}' format: { aPresenter model codeSnippet }
]

{ #category : 'inherited forwarding' }
PRCRemoteObject >> executeMethod: arg1 [

	^ connection invoke: self selector: #executeMethod: arguments: { arg1 }
]

{ #category : 'inherited forwarding' }
PRCRemoteObject >> flag: anObject [

	^ connection invoke: self selector: #flag: arguments: { anObject }
]

{ #category : 'inherited forwarding' }
PRCRemoteObject >> fuelPointsTo: anObject [

	^ connection invoke: self selector: #fuelPointsTo: arguments: { anObject }
]

{ #category : 'inherited forwarding' }
PRCRemoteObject >> initialize [

	^ connection invoke: self selector: #initialize arguments: #(  )
]

{ #category : 'inherited forwarding' }
PRCRemoteObject >> insIsEqual: anObject [

	^ connection invoke: self selector: #insIsEqual: arguments: { anObject }
]

{ #category : 'inherited forwarding' }
PRCRemoteObject >> instVarNamed: arg1 [

	^ connection invoke: self selector: #instVarNamed: arguments: { arg1 }
]

{ #category : 'inherited forwarding' }
PRCRemoteObject >> instVarsInclude: anObject [

	^ connection invoke: self selector: #instVarsInclude: arguments: { anObject }
]

{ #category : 'inherited forwarding' }
PRCRemoteObject >> isImmediateObject [

	^ connection invoke: self selector: #isImmediateObject arguments: #(  )
]

{ #category : 'inherited forwarding' }
PRCRemoteObject >> metaLinkOptions [

	^ connection invoke: self selector: #metaLinkOptions arguments: #(  )
]

{ #category : 'inherited forwarding' }
PRCRemoteObject >> nextInstance [

	^ connection invoke: self selector: #nextInstance arguments: #(  )
]

{ #category : 'inherited forwarding' }
PRCRemoteObject >> nextObject [

	^ connection invoke: self selector: #nextObject arguments: #(  )
]

{ #category : 'inherited forwarding' }
PRCRemoteObject >> nonAnonymousClass [

	^ connection invoke: self selector: #nonAnonymousClass arguments: #(  )
]

{ #category : 'inherited forwarding' }
PRCRemoteObject >> pointersTo [

	^ connection invoke: self selector: #pointersTo arguments: #(  )
]

{ #category : 'inherited forwarding' }
PRCRemoteObject >> pointersToAmong: arg1 [

	^ connection invoke: self selector: #pointersToAmong: arguments: { arg1 }
]

{ #category : 'inherited forwarding' }
PRCRemoteObject >> pointersToExcept: arg1 [

	^ connection invoke: self selector: #pointersToExcept: arguments: { arg1 }
]

{ #category : 'inherited forwarding' }
PRCRemoteObject >> pointersToExcept: anObject among: otherObject [

	^ connection invoke: self selector: #pointersToExcept:among: arguments: {
			  anObject.
			  otherObject }
]

{ #category : 'inherited forwarding' }
PRCRemoteObject >> pointsTo: anObject [

	^ connection invoke: self selector: #pointsTo: arguments: { anObject }
]

{ #category : 'private' }
PRCRemoteObject >> prcConnection [
^ connection
]

{ #category : 'private' }
PRCRemoteObject >> prcInitializeOn: aConnection reference: aReference [
connection := aConnection.
reference := aReference.
^ self
]

{ #category : 'private' }
PRCRemoteObject >> prcInspect: aBlock ifDisconnected: aFallback [
	"Inspection must tolerate absent connections and check/use close races."

	(connection isNil or: [ connection isRunning not ])
		ifTrue: [ ^ aFallback value ].
	^ aBlock
		on: PRCConnectionClosed , PRCLocalConnectionClosed
		do: [ :e | aFallback value ]
]

{ #category : 'private' }
PRCRemoteObject >> prcInspectionClass [

	^ (PRCInspectionResolver on: self) resolvedClass
]

{ #category : 'inspections' }
PRCRemoteObject >> prcInspectionCollector [
	"Answer the collector that gathers the inspector panels for this proxy. A subclass may answer a specialized collector when a kind needs different collection semantics."
	^ PRCInspectionCollector on: self inspectionClass: self prcInspectionClass
]

{ #category : 'inspections' }
PRCRemoteObject >> prcInspectionMethodFor: aSymbol [
	"Answer the local method that renders an inspection tab, preferring an override on the proxy class."
	| method |
	method := ( PRCRemoteObject localClassOf: self ) lookupSelector: aSymbol.
	method ifNotNil: [ ^ method ].
	^ self prcInspectionClass lookupSelector: aSymbol
]

{ #category : 'paging' }
PRCRemoteObject >> prcLocalClass [
	"Answer the real local class of this proxy, bypassing the forwarded class protocol."
	^ PRCRemoteObject localClassOf: self
]

{ #category : 'printing' }
PRCRemoteObject >> prcLocalPrintString [
	"Describe an unavailable proxy without forwarding any messages."

	^ 'a remote ' , self prcRemoteClassName , ' (unavailable)'
]

{ #category : 'private' }
PRCRemoteObject >> prcReference [
^ reference
]

{ #category : 'proxy' }
PRCRemoteObject >> prcRelease [
	"Revoke this proxy's remote ID for every alias in the session. Only use when ownership calls for revocation; normally allow the proxy to be collected and cleaned up automatically."
	^ self prcConnection release: self timeoutMilliseconds: 3000
]

{ #category : 'private' }
PRCRemoteObject >> prcRemoteClassName [
	"Answer the class name recorded in this proxy reference metadata."

	^ reference metadata at: 'className' ifAbsent: [ 'remote object' ]
]

{ #category : 'inspections' }
PRCRemoteObject >> prcRemoteKind [
	"Answer the kind recorded for class exports ('class' or 'metaclass'), or nil for other objects."
	^ reference metadata at: 'kind' ifAbsent: [ nil ]
]

{ #category : 'printing' }
PRCRemoteObject >> printOn: aStream [
	"Tool-side stream printing must not start another remote request."

	aStream nextPutAll: self prcLocalPrintString
]

{ #category : 'printing' }
PRCRemoteObject >> printString [
	"Never fall back through ProtoObject: missing printing messages forward again."

	^ [
		connection ifNil: [ ^ self prcLocalPrintString ].
		connection isRunning ifFalse: [ ^ self prcLocalPrintString ].
		connection invoke: self selector: #printString arguments: #() ]
		on: Error
		do: [ :e | self prcLocalPrintString ]
]

{ #category : 'inherited forwarding' }
PRCRemoteObject >> rFwithArgs: arg1 executeMethod: arg2 [

	^ connection invoke: self selector: #rFwithArgs:executeMethod: arguments: {
			  arg1.
			  arg2 }
]

{ #category : 'inherited forwarding' }
PRCRemoteObject >> rfIsEqual: arg1 [

	^ connection invoke: self selector: #rfIsEqual: arguments: { arg1 }
]

{ #category : 'inherited forwarding' }
PRCRemoteObject >> tryPrimitive: arg1 withArgs: arg2 [

	^ connection invoke: self selector: #tryPrimitive:withArgs: arguments: {
			  arg1.
			  arg2 }
]

{ #category : 'evaluating' }
PRCRemoteObject >> withArgs: anObject executeMethod: otherObject [
	"A compiled method cannot cross images. Code must be evaluated at the receiver's home image with the Evaluator service; fail clearly here instead of sending a useless method reference."
	^ PRCInvalidTargetError signal: 'Cannot execute a locally compiled method on a remote receiver; use remote evaluation'
]
