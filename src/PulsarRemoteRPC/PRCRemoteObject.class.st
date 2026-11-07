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
"
Class {
	#name : 'PRCRemoteObject',
	#superclass : 'ProtoObject',
	#instVars : [
		'connection',
		'reference'
	],
	#category : 'PulsarRemoteRPC',
	#package : 'PulsarRemoteRPC'
}

{ #category : 'private' }
PRCRemoteObject class >> isProxy: anObject [
^ (self localClassOf: anObject) == self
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

{ #category : 'inherited forwarding' }
PRCRemoteObject >> allInspectorNodes [

	^ super allInspectorNodes 
	"^ connection invoke: self selector: #'allInspectorNodes' arguments: #() timeoutMilliseconds: 3000"
]

{ #category : 'inherited forwarding' }
PRCRemoteObject >> allModelInspectorNodes [
^ connection invoke: self selector: #'allModelInspectorNodes' arguments: #() timeoutMilliseconds: 3000
]

{ #category : 'inherited forwarding' }
PRCRemoteObject >> allSelectorsToTestInMethodFinder [
^ connection invoke: self selector: #'allSelectorsToTestInMethodFinder' arguments: #() timeoutMilliseconds: 3000
]

{ #category : 'inherited forwarding' }
PRCRemoteObject >> become: arg1 [
^ connection invoke: self selector: #'become:' arguments: { arg1 } timeoutMilliseconds: 3000
]

{ #category : 'inherited forwarding' }
PRCRemoteObject >> becomeForward: arg1 [
^ connection invoke: self selector: #'becomeForward:' arguments: { arg1 } timeoutMilliseconds: 3000
]

{ #category : 'inherited forwarding' }
PRCRemoteObject >> becomeForward: arg1 copyHash: arg2 [
^ connection invoke: self selector: #'becomeForward:copyHash:' arguments: { arg1. arg2 } timeoutMilliseconds: 3000
]

{ #category : 'inherited forwarding' }
PRCRemoteObject >> class [
^ connection invoke: self selector: #'class' arguments: #() timeoutMilliseconds: 3000
]

{ #category : 'private' }
PRCRemoteObject >> doesNotUnderstand: aMessage [
	"Forward ordinary selectors. Explicit inherited forwarding methods handle selectors that would otherwise be implemented by ProtoObject."
^ connection invoke: self selector: aMessage selector
    arguments: aMessage arguments timeoutMilliseconds: 3000
]

{ #category : 'inherited forwarding' }
PRCRemoteObject >> evaluatorInitialText: aStObjectContextPresenter [ 

	^ '{1}' format: { aStObjectContextPresenter model codeSnippet } 
]

{ #category : 'inherited forwarding' }
PRCRemoteObject >> executeMethod: arg1 [
^ connection invoke: self selector: #'executeMethod:' arguments: { arg1 } timeoutMilliseconds: 3000
]

{ #category : 'inherited forwarding' }
PRCRemoteObject >> flag: arg1 [
^ connection invoke: self selector: #'flag:' arguments: { arg1 } timeoutMilliseconds: 3000
]

{ #category : 'inherited forwarding' }
PRCRemoteObject >> fuelPointsTo: arg1 [
^ connection invoke: self selector: #'fuelPointsTo:' arguments: { arg1 } timeoutMilliseconds: 3000
]

{ #category : 'inherited forwarding' }
PRCRemoteObject >> initialize [
^ connection invoke: self selector: #'initialize' arguments: #() timeoutMilliseconds: 3000
]

{ #category : 'inherited forwarding' }
PRCRemoteObject >> insIsEqual: arg1 [
^ connection invoke: self selector: #'insIsEqual:' arguments: { arg1 } timeoutMilliseconds: 3000
]

{ #category : 'inspection' }
PRCRemoteObject >> inspectionContexts [
	"Answer contexts built in this image from the locally resolved class."

	^ (PRCInspectionCollector on: self inspectionClass: self prcInspectionClass) collectInspectionContexts
]

{ #category : 'inspection' }
PRCRemoteObject >> inspectionMeta: aBuilder [
	"Browse the locally resolved class instead of the remote class object."

	^ aBuilder instantiate: PRCRemoteMetaBrowserPresenter on: self
]

{ #category : 'inspection' }
PRCRemoteObject >> inspectionRaw: aBuilder [
	"Render raw state with field nodes built locally for the resolved class."

	^ aBuilder instantiate: PRCRemoteRawInspectionPresenter on: self
]

{ #category : 'inherited forwarding' }
PRCRemoteObject >> inspectorIconName [
^ connection invoke: self selector: #'inspectorIconName' arguments: #() timeoutMilliseconds: 3000
]

{ #category : 'inherited forwarding' }
PRCRemoteObject >> inspectorNodes [

	^ super  inspectorNodes
	"^ connection invoke: self selector: #'inspectorNodes' arguments: #() timeoutMilliseconds: 3000"
]

{ #category : 'inherited forwarding' }
PRCRemoteObject >> inspectorPerform: arg1 [
^ connection invoke: self selector: #'inspectorPerform:' arguments: { arg1 } timeoutMilliseconds: 3000
]

{ #category : 'inspection' }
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

{ #category : 'inherited forwarding' }
PRCRemoteObject >> instVarNamed: arg1 [

	^ connection
		  invoke: self
		  selector: #instVarNamed:
		  arguments: { arg1 }
		  timeoutMilliseconds: 3000
]

{ #category : 'inherited forwarding' }
PRCRemoteObject >> instVarsInclude: arg1 [
^ connection invoke: self selector: #'instVarsInclude:' arguments: { arg1 } timeoutMilliseconds: 3000
]

{ #category : 'inherited forwarding' }
PRCRemoteObject >> isImmediateObject [
^ connection invoke: self selector: #'isImmediateObject' arguments: #() timeoutMilliseconds: 3000
]

{ #category : 'inherited forwarding' }
PRCRemoteObject >> metaLinkOptions [
^ connection invoke: self selector: #'metaLinkOptions' arguments: #() timeoutMilliseconds: 3000
]

{ #category : 'inherited forwarding' }
PRCRemoteObject >> nextInstance [
^ connection invoke: self selector: #'nextInstance' arguments: #() timeoutMilliseconds: 3000
]

{ #category : 'inherited forwarding' }
PRCRemoteObject >> nextObject [
^ connection invoke: self selector: #'nextObject' arguments: #() timeoutMilliseconds: 3000
]

{ #category : 'inherited forwarding' }
PRCRemoteObject >> nonAnonymousClass [
^ connection invoke: self selector: #'nonAnonymousClass' arguments: #() timeoutMilliseconds: 3000
]

{ #category : 'inherited forwarding' }
PRCRemoteObject >> pointersTo [
^ connection invoke: self selector: #'pointersTo' arguments: #() timeoutMilliseconds: 3000
]

{ #category : 'inherited forwarding' }
PRCRemoteObject >> pointersToAmong: arg1 [
^ connection invoke: self selector: #'pointersToAmong:' arguments: { arg1 } timeoutMilliseconds: 3000
]

{ #category : 'inherited forwarding' }
PRCRemoteObject >> pointersToExcept: arg1 [
^ connection invoke: self selector: #'pointersToExcept:' arguments: { arg1 } timeoutMilliseconds: 3000
]

{ #category : 'inherited forwarding' }
PRCRemoteObject >> pointersToExcept: arg1 among: arg2 [
^ connection invoke: self selector: #'pointersToExcept:among:' arguments: { arg1. arg2 } timeoutMilliseconds: 3000
]

{ #category : 'inherited forwarding' }
PRCRemoteObject >> pointsTo: arg1 [
^ connection invoke: self selector: #'pointsTo:' arguments: { arg1 } timeoutMilliseconds: 3000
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
PRCRemoteObject >> prcInspectionClass [

	^ (PRCInspectionResolver on: self) resolvedClass
]

{ #category : 'private' }
PRCRemoteObject >> prcInspectionMethodFor: aSymbol [
	"Answer the local method that renders an inspection tab, preferring a proxy override."

	| method |
	method := PRCRemoteObject lookupSelector: aSymbol.
	method ifNotNil: [ ^ method ].
	^ self prcInspectionClass lookupSelector: aSymbol
]

{ #category : 'private' }
PRCRemoteObject >> prcReference [
^ reference
]

{ #category : 'private' }
PRCRemoteObject >> prcRemoteClassName [
	"Answer the class name recorded in this proxy reference metadata."

	^ reference metadata at: 'className' ifAbsent: [ 'remote object' ]
]

{ #category : 'inherited forwarding' }
PRCRemoteObject >> rFwithArgs: arg1 executeMethod: arg2 [
^ connection invoke: self selector: #'rFwithArgs:executeMethod:' arguments: { arg1. arg2 } timeoutMilliseconds: 3000
]

{ #category : 'inherited forwarding' }
PRCRemoteObject >> rfIsEqual: arg1 [
^ connection invoke: self selector: #'rfIsEqual:' arguments: { arg1 } timeoutMilliseconds: 3000
]

{ #category : 'inherited forwarding' }
PRCRemoteObject >> tryPrimitive: arg1 withArgs: arg2 [
^ connection invoke: self selector: #'tryPrimitive:withArgs:' arguments: { arg1. arg2 } timeoutMilliseconds: 3000
]

{ #category : 'inherited forwarding' }
PRCRemoteObject >> withArgs: arg1 executeMethod: arg2 [
^ connection invoke: self selector: #'withArgs:executeMethod:' arguments: { arg1. arg2 } timeoutMilliseconds: 3000
]
