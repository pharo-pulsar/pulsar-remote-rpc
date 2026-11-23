"
The proxy form an ordered collection (Array or OrderedCollection) owned by the peer image of a Pulsar RPC connection takes. Like every proxy it is the canonical local identity of the remote reference, not a copy of the collection; only exact Array and OrderedCollection decode to this class, while collection subclasses fall back to the plain PRCRemoteObject because the page protocol cannot represent their extra state.

One design decision shapes the rest: local blocks and remote data never mix. Enumerating operations run in this image — the proxy streams bounded pages from the peer and feeds the elements to your closure — so blocks keep their home frames here and only items travel the wire. Mapping and filtering therefore answer plain local collections whose elements are ordinary values or canonical proxies. Conversely, sending a block-carrying message to the peer is refused with an error rather than attempted, since the peer cannot run a local closure; block-free messages (mutation, domain selectors) still go to the peer through the inherited proxy machinery.

The proxy keeps no local snapshot. Size reflects the live target on each access, iteration is not atomic, and a concurrent mutation in the peer can change the contents mid-traversal. Pages default to 128 items and may be adjusted down, though the owner may answer even fewer per page to stay within its byte budget.

```smalltalk
""Owning image: a service exports an array""
server dispatcher register: 'numbers' withSessionDo: [ :ignored :session |
	session export: (1 to: 300) asArray ].

""Client image: iterating the proxy runs locally, data streams in pages""
numbers := client proxyFor: (client call: 'numbers' with: nil timeoutMilliseconds: 3000).
numbers collect: [ :each | each * 2 ].  ""=> local OrderedCollection; blocks never cross the wire""
numbers size.                           ""=> 300, one round trip; the target stays live""
numbers sort: [ :a :b | true ].         ""=> error: the block cannot be sent to the peer""
```

The connection selects this proxy from the exported class name in the reference metadata (see `PRCConnection>>#proxyClassFor:`); pages are served by PRCCollectionService, which every connection installs automatically. See `PRCRemoteObject` for general proxy behavior, and `PRCRemoteBlockClosure` for the opposite case: a block that does cross the wire is proxied and runs remotely.
"
Class {
	#name : 'PRCRemoteCollection',
	#superclass : 'PRCRemoteObject',
	#instVars : [
		'pageSize'
	],
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'testing' }
PRCRemoteCollection class >> isPagingClassNamed: aString [
	"The page wire protocol understands exact ordered collection classes; subclasses may carry state a page cannot represent. Dictionaries have their own gate and entry protocol; a future Set gate would extend this predicate."
	^ aString = 'Array' or: [ aString = 'OrderedCollection' ]
]

{ #category : 'proxy protocol' }
PRCRemoteCollection class >> prcRefusedBlockSelectors [
	"Block-carrying messages that would mutate the peer collection if delegated to a local copy, or whose local execution would misrepresent a snapshot. The proxy refuses them instead of silently changing a copy."
	^ #( #sort: #replace: #removeAllSuchThat: #fillFrom:with: #writeStreamDo:
		#do:displayingProgress: #do:displayingProgress:every: )
]

{ #category : 'proxy protocol' }
PRCRemoteCollection class >> prcSupportsBlockDelegation [
	"Answer whether block-carrying messages this proxy does not implement may run over a materialized local collection."
	^ true
]

{ #category : 'proxy protocol' }
PRCRemoteCollection class >> proxyProtocolSelectors [
	"Every local selector is proxy protocol: it shadows a message the remote collection could answer itself. Everything else is delegated to a materialized local collection by doesNotUnderstand:, or refused through prcRefusedBlockSelectors."
	^ #(addIfNotPresent:ifPresentDo: allSatisfy: anySatisfy: at: at:ifAbsent: collect: detect: detect:ifNone: do: doesNotUnderstand: first ifEmpty: ifEmpty:ifNotEmpty: ifNotEmpty: inject:into: isEmpty last notEmpty reduce: reject: remove:ifAbsent: respondsTo: select: size species )
]

{ #category : 'accessing' }
PRCRemoteCollection >> addIfNotPresent: anObject ifPresentDo: aBlock [
	"Add anObject when absent, otherwise evaluate aBlock; the block stays here."
	( self includes: anObject )
		ifTrue: [ aBlock value ]
		ifFalse: [ self add: anObject ].
	^ anObject
]

{ #category : 'testing' }
PRCRemoteCollection >> allSatisfy: aBlock [
	"Test elements in this image while streaming pages; answer false as soon as one fails."
	self do: [ :each | (aBlock value: each) ifFalse: [ ^ false ] ].
	^ true
]

{ #category : 'testing' }
PRCRemoteCollection >> anySatisfy: aBlock [
	"Test elements in this image while streaming pages; answer true as soon as one matches."
	self do: [ :each | (aBlock value: each) ifTrue: [ ^ true ] ].
	^ false
]

{ #category : 'accessing' }
PRCRemoteCollection >> at: anIndex [
	"Fetch exactly one one-based item from the current target collection. A non-scalar item becomes a canonical proxy; this is a remote round trip."
	| page |
	page := self prcPageFrom: anIndex count: 1.
	(page at: 'items') isEmpty ifTrue: [ self error: 'Index out of bounds' ].
	^ (page at: 'items') first
]

{ #category : 'accessing' }
PRCRemoteCollection >> at: anIndex ifAbsent: aBlock [
	"Answer the element at a one-based index; run aBlock when the index is out of range. The block stays here."
	( anIndex isInteger and: [ anIndex between: 1 and: self size ] )
		ifFalse: [ ^ aBlock value ].
	^ self at: anIndex
]

{ #category : 'collecting' }
PRCRemoteCollection >> collect: aBlock [
	"Map every element through a block in this image. Elements stream in pages and the block never crosses the wire."
	^ self prcLocalSpecies streamContents: [ :stream |
		self do: [ :each | stream nextPut: ( aBlock value: each ) ] ]
]

{ #category : 'iterating' }
PRCRemoteCollection >> detect: aBlock [
	^ self detect: aBlock ifNone: [ self error: 'No matching element' ]
]

{ #category : 'iterating' }
PRCRemoteCollection >> detect: aBlock ifNone: noneBlock [
	"Answer the first element satisfying the block, stopping the traversal at once. The test runs in this image."
	self do: [ :each | (aBlock value: each) ifTrue: [ ^ each ] ].
	^ noneBlock value
]

{ #category : 'iterating' }
PRCRemoteCollection >> do: aBlock [
	"Fix the initial size for this traversal and advance by the server-returned next index. A concurrent target mutation can still change membership or invalidate an index."
	| next last page |
	next := 1.
	last := self size.
	[ next <= last ] whileTrue: [
		page := self prcPageFrom: next count: (pageSize min: last - next + 1).
		(page at: 'items') do: aBlock.
		next := page at: 'next' ].
	^ self
]

{ #category : 'proxy protocol' }
PRCRemoteCollection >> doesNotUnderstand: aMessage [
	"Block-carrying messages run here over a materialized local collection of the mirroring species, so they get the real Pharo implementation. Block-free messages still go to the peer through the proxy machinery. Messages that would rewrite the peer are refused instead of mutating a local copy."
	| arguments |
	( aMessage arguments anySatisfy: [ :each | each isKindOf: BlockClosure ] )
		ifFalse: [ ^ super doesNotUnderstand: aMessage ].
	( self prcLocalClass prcRefusedBlockSelectors includes: aMessage selector )
		ifTrue: [ ^ ShouldNotImplement signalFor: aMessage selector ].
	( self prcLocalClass prcSupportsBlockDelegation
		and: [ self prcLocalSpecies canUnderstand: aMessage selector ] )
			ifFalse: [ ^ self prcSignalBlockRefusal: aMessage selector ].
	arguments := aMessage arguments collect: [ :each | self prcMaterializedArgument: each ].
	^ self prcLocalCollection perform: aMessage selector withArguments: arguments
]

{ #category : 'accessing' }
PRCRemoteCollection >> first [
	"Answer the current first item, or fail when the target collection is empty."
	self isEmpty ifTrue: [ self error: 'Cannot answer the first element of an empty collection' ].
	^ self at: 1
]

{ #category : 'testing' }
PRCRemoteCollection >> ifEmpty: aBlock [
	"Answer the block result when the target collection is empty, otherwise answer this proxy. The block runs in this image."
	
	self isEmpty ifTrue: [ ^ aBlock value ].
]

{ #category : 'testing' }
PRCRemoteCollection >> ifEmpty: emptyBlock ifNotEmpty: notEmptyBlock [
	"Answer exactly one block result without fetching items. Both blocks run in this image; the second receives this proxy if it takes an argument."
	self isEmpty ifTrue: [ ^ emptyBlock value ].
	^ notEmptyBlock cull: self
]

{ #category : 'testing' }
PRCRemoteCollection >> ifNotEmpty: aBlock [
	"Answer the block result when the target collection has items, otherwise answer this proxy. The block runs in this image."
	self notEmpty ifTrue: [ ^ aBlock value ].
	^ self
]

{ #category : 'iterating' }
PRCRemoteCollection >> inject: initial into: aBlock [
	"Fold the remote elements in this image; elements stream in pages and the block never crosses the wire."
	| result |
	result := initial.
	self do: [ :each | result := aBlock value: result value: each ].
	^ result
]

{ #category : 'testing' }
PRCRemoteCollection >> isEmpty [
	"Answer whether the target collection currently has no items; no items are fetched."
	^ self size = 0
]

{ #category : 'accessing' }
PRCRemoteCollection >> last [
	"Answer the current last item, or fail when the target collection is empty."
	self isEmpty ifTrue: [ self error: 'Cannot answer the last element of an empty collection' ].
	^ self at: self size
]

{ #category : 'testing' }
PRCRemoteCollection >> notEmpty [
	^ self size > 0
]

{ #category : 'initializing' }
PRCRemoteCollection >> prcInitializeOn: aConnection reference: aReference [
	super prcInitializeOn: aConnection reference: aReference.
	pageSize := 128.
	^ self
]

{ #category : 'paging' }
PRCRemoteCollection >> prcLocalCollection [
	"Materialize the remote elements into an instance of the mirroring local species. Use it when a method needs random access or to zip against another collection; paging keeps round trips proportional to pages, not elements."
	^ self prcLocalSpecies streamContents: [ :stream |
		self do: [ :each | stream nextPut: each ] ]
]

{ #category : 'paging' }
PRCRemoteCollection >> prcLocalCollectionFrom: aCollection [
	"Answer aCollection copied into the mirroring local species."
	^ self prcLocalSpecies streamContents: [ :stream | stream nextPutAll: aCollection ]
]

{ #category : 'paging' }
PRCRemoteCollection >> prcLocalSpecies [
	"Answer the local class that mirrors the remote collection's own class. Only locally known sequenceable classes can be materialized with streamContents:, because other species need different constructors; anything else falls back to OrderedCollection."
	| class |
	class := [ Smalltalk globals at: self prcRemoteClassName asSymbol ifAbsent: [ nil ] ]
		on: Error do: [ :ignored | nil ].
	( class notNil and: [
		class isBehavior and: [ class inheritsFrom: SequenceableCollection ] ] )
			ifTrue: [ ^ class ].
	^ OrderedCollection
]

{ #category : 'proxy protocol' }
PRCRemoteCollection >> prcMaterializedArgument: anObject [
	"Pass values and blocks through; materialize remote sequence arguments so zipping and sub-collection methods do not degrade into a round trip per element."
	| class |
	class := PRCRemoteObject localClassOf: anObject.
	( class == PRCRemoteCollection or: [ class inheritsFrom: PRCRemoteCollection ] )
		ifTrue: [
			( class == PRCRemoteDictionary or: [ class inheritsFrom: PRCRemoteDictionary ] )
				ifFalse: [ ^ anObject prcLocalCollection ] ].
	^ anObject
]

{ #category : 'proxy' }
PRCRemoteCollection >> prcPageFrom: start count: count [
	"Fetch one bounded page beginning at the one-based start index. Answer a map with items, start, next, size and done. Convert reference items to canonical proxies; continue at the returned next index because the server may stop early to meet its byte limit."
	| response |
	self prcConnection validateRemoteReference: self prcReference.
	response := self prcConnection call: 'Collection.page' with: (Dictionary newFrom: {
		'receiver' -> self prcReference . 'start' -> start . 'count' -> count }) timeoutMilliseconds: 3000.
	response at: 'items' put: ((response at: 'items') collect: [ :item | self prcConnection objectFor: item ]).
	^ response
]

{ #category : 'proxy' }
PRCRemoteCollection >> prcPageSize [
	^ pageSize
]

{ #category : 'proxy' }
PRCRemoteCollection >> prcPageSize: anInteger [
	"Set the maximum number of items requested by do: per page (1 through 128). Individual pages may be shorter to meet the byte budget."
	(anInteger isInteger and: [ anInteger between: 1 and: 128 ])
		ifFalse: [ PRCConfigurationError signal: 'Invalid remote collection page size' ].
	pageSize := anInteger
]

{ #category : 'proxy protocol' }
PRCRemoteCollection >> prcSignalBlockRefusal: aSelector [
	"Signal locally: this proxy cannot run aSelector over a local copy."
	^ Error signal: 'A remote collection cannot send ' , aSelector asString
		, ' to the peer: the block cannot cross the wire and the message is not supported locally.'
]

{ #category : 'folding' }
PRCRemoteCollection >> reduce: binaryBlock [
	"Left fold seeded with the first element. An empty receiver raises here, not on the peer."
	| result started |
	started := false.
	self do: [ :each |
		started
			ifTrue: [ result := binaryBlock value: result value: each ]
			ifFalse: [ result := each. started := true ] ].
	started ifFalse: [ ^ Error signal: 'Cannot reduce an empty collection' ].
	^ result
]

{ #category : 'collecting' }
PRCRemoteCollection >> reject: aBlock [
	"Answer the elements that do not satisfy the block, in the local species that mirrors the remote class."
	^ self prcLocalSpecies streamContents: [ :stream |
		self do: [ :each | ( aBlock value: each ) ifFalse: [ stream nextPut: each ] ] ]
]

{ #category : 'accessing' }
PRCRemoteCollection >> remove: anObject ifAbsent: aBlock [
	"Remove one occurrence on the peer, or answer the block result when absent."
	( self includes: anObject ) ifFalse: [ ^ aBlock value ].
	^ self remove: anObject
]

{ #category : 'proxy protocol' }
PRCRemoteCollection >> respondsTo: aSelector [
	"Answer whether this proxy answers aSelector locally: either a real method or the block-delegation path over the mirroring species. Refused selectors answer false because calling them raises ShouldNotImplement."
	( self prcLocalClass prcRefusedBlockSelectors includes: aSelector )
		ifTrue: [ ^ false ].
	^ ( self prcLocalClass canUnderstand: aSelector )
		or: [ self prcLocalClass prcSupportsBlockDelegation
			and: [ self prcLocalSpecies canUnderstand: aSelector ] ]
]

{ #category : 'collecting' }
PRCRemoteCollection >> select: aBlock [
	"Answer the elements that satisfy the block, in the local species that mirrors the remote class."
	^ self prcLocalSpecies streamContents: [ :stream |
		self do: [ :each | ( aBlock value: each ) ifTrue: [ stream nextPut: each ] ] ]
]

{ #category : 'accessing' }
PRCRemoteCollection >> size [
	"Answer how many items the target collection currently holds. One round trip; a concurrent mutation may change it afterwards."

	^ self prcConnection invoke: self selector: #size arguments: #(  )
]

{ #category : 'accessing' }
PRCRemoteCollection >> species [
	"Answer the local class that mirrors the remote collection's own class."
	^ self prcLocalSpecies
]
