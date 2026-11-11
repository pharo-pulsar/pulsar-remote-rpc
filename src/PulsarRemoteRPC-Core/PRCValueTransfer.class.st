"
A marker that sets one application argument or result apart from the protocol's own scaffolding at the RPC boundary. The wire maps and argument arrays that carry a call are structural: the codec descends into them and encodes each part recursively. An application value must not be taken apart that way, since decomposition loses its identity, so wrapping it in PRCValueTransfer tells the codec to stop recursing and encode the wrapped object as one value — a small scalar or small literal-closed container within the copy budget travels by value; anything else is published under its identity and rebuilt on the peer as a proxy, keeping aliasing intact.

Wrapping also defers side effects. Automatic publication of new references happens only when PRCReferenceCodec encodes the frame, recording into the frame's journal of publications; a failed encoding can therefore roll back publications made for a frame that never went out.

The marker carries a flag recording which way the value is moving. An argument transfer may additionally copy a literal-closed container — when it fits the budget and the peer does not already hold it, which is what lets the peer iterate a small client-side collection with its own blocks. A result leaves the flag off and crosses as one reference instead, so remote collections keep their paging views and remote objects keep their aliases.

```smalltalk
""Argument transfer, what a client send wraps each application argument in:""
PRCValueTransfer on: (Set with: 1 with: 2) copyContainers: true.

""Result transfer, what the owning image's services wrap their answer in:""
PRCValueTransfer on: dictionaryResult.  ""crosses as one reference even though it is a Dictionary""
```

The codec unwraps the marker in `PRCReferenceCodec>>#encode:depth:publications:`, applying the copy policy defined by PRCObjectService; the services named above and `PRCRemoteBlockClosure>>#prcValueWithArguments:` are the usual producers, so application code rarely wraps values by hand. See `PRCRemoteObject` for the receiving side of a transferred value.
"
Class {
	#name : 'PRCValueTransfer',
	#superclass : 'Object',
	#instVars : [
		'value',
		'copyContainers'
	],
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'private' }
PRCValueTransfer class >> on: anObject [
^ self new value: anObject; yourself
]

{ #category : 'private' }
PRCValueTransfer class >> on: anObject copyContainers: aBoolean [
^ self new value: anObject; copyContainers: aBoolean; yourself
]

{ #category : 'private' }
PRCValueTransfer >> copyContainers [
	"Answer whether this transfer may copy literal-closed containers instead of
	exporting them. Only argument transfers set this; results keep traveling as
	references so paging views and remote identity survive."
^ copyContainers == true
]

{ #category : 'private' }
PRCValueTransfer >> copyContainers: aBoolean [
copyContainers := aBoolean
]

{ #category : 'private' }
PRCValueTransfer >> value [
^ value
]

{ #category : 'private' }
PRCValueTransfer >> value: anObject [
value := anObject
]
