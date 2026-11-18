"
I build inspector tabs for a proxy whose object is owned by another image.

The proxy's own class is an RPC implementation detail, not the class the user wants to browse, so I take the inspection pragmas from a separate local `inspectionClass` and bind every resulting `StInspectionContext` to the proxy. `PRCInspectionResolver` normally chooses that class from the remote class name, falling back through the remote superclass chain. The split is the reason the class exists: the proxy supplies identity and forwarding, while the resolved class supplies the tab definitions.

I reuse the standard inspection-collection pipeline for ordering, deduplication and error contexts, but collection is purely local: no remote code is evaluated while contexts are gathered. When the inspector later builds a tab, its presentation method runs in this image with the proxy as receiver, and any remote state it reads is forwarded to the owning image.

The inspector reaches me through the proxy:

```smalltalk
remoteObject inspectionContexts
```

See `PRCRemoteObject>>#inspectionContexts` and `PRCInspectionResolver`.
"
Class {
	#name : 'PRCInspectionCollector',
	#superclass : 'StInspectionCollector',
	#instVars : [
		'inspectionClass'
	],
	#category : 'PulsarRemoteRPC-Client',
	#package : 'PulsarRemoteRPC-Client'
}

{ #category : 'instance creation' }
PRCInspectionCollector class >> on: anObject inspectionClass: aClass [

	^ self new
		  inspectedObject: anObject;
		  inspectionClass: aClass;
		  yourself
]

{ #category : 'collecting' }
PRCInspectionCollector >> basicContextFromPragma: aPragma [
	"Build the context locally and let the proxy run the panel's configuration method 
	 in this image. Forwarding it to the peer would send a UI presenter across the wire 
	 and can deadlock or auto-debug the peer."
	| context |
	context := StInspectionContext fromPragma: aPragma.
	context inspectedObject: self inspectedObject.
	( self inspectedObject prcInspectionMethodFor: context contextMethodSelector ) ifNotNil: [ :method |
		method valueWithReceiver: self inspectedObject arguments: { context } ].
	^ context
]

{ #category : 'overridden' }
PRCInspectionCollector >> collectPragmas: aPragmaName [

	^ Pragma allNamed: aPragmaName from: self inspectionClass to: ProtoObject
]

{ #category : 'accessing' }
PRCInspectionCollector >> inspectionClass [

	^ inspectionClass
]

{ #category : 'accessing' }
PRCInspectionCollector >> inspectionClass: aClass [

	inspectionClass := aClass
]
