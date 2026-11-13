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

{ #category : 'instance creation' }
PRCRemoteCollection class >> isPagingClassNamed: aString [
	"The page wire protocol understands exact ordered collection classes; subclasses may carry state a page cannot represent. Extend this gate together with Set and Dictionary page operations."
	^ aString = 'Array' or: [ aString = 'OrderedCollection' ]
]

{ #category : 'accessing' }
PRCRemoteCollection class >> proxyProtocolSelectors [
	^ super proxyProtocolSelectors , #(#allSatisfy: #anySatisfy: #at: #collect: #count: #detect: #detect:ifNone: #do: #do:separatedBy: #doWithIndex: #doesNotUnderstand: #first #ifEmpty: #ifEmpty:ifNotEmpty: #ifNotEmpty: #inject:into: #isEmpty #last #noneSatisfy: #notEmpty #reject: #reverseDo: #select: #size #with:do: #withIndexDo:)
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

{ #category : 'iterating' }
PRCRemoteCollection >> collect: aBlock [
	"Map every element of the remote collection through a block in this image; the answer is a local OrderedCollection. Elements stream in pages and the block never crosses the wire."
	| result |
	result := OrderedCollection new.
	self do: [ :each | result add: (aBlock value: each) ].
	^ result
]

{ #category : 'iterating' }
PRCRemoteCollection >> count: aBlock [
	"Count the elements satisfying the block in this image."
	| total |
	total := 0.
	self do: [ :each | (aBlock value: each) ifTrue: [ total := total + 1 ] ].
	^ total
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

{ #category : 'iterating' }
PRCRemoteCollection >> do: aBlock separatedBy: separationBlock [
	"Evaluate the separator between elements, never before the first nor after the last."
	| first |
	first := true.
	self do: [ :each |
		first
			ifTrue: [ first := false ]
			ifFalse: [ separationBlock value ].
		aBlock value: each ]
]

{ #category : 'iterating' }
PRCRemoteCollection >> doWithIndex: aBlock [
	"Enumerate elements paired with their one-based index. 
	 Elements stream in pages and the block runs in this image."
	
	^ self withIndexDo: aBlock
]

{ #category : 'Protocol (Protocol (Protocol (Protocol (proxy) - 4 selector(s)) - 1 selector(s)) - 1 selector(s)) - 1 selector(s)' }
PRCRemoteCollection >> doesNotUnderstand: aMessage [
	"Domain and mutation messages still run on the peer through the inherited proxy machinery. Messages carrying a block stay in this image: the peer cannot run a local closure and its non-local return would fail far from its home frame. Iterate with do:, collect:, select:, detect: or inject:into: here instead."
	(aMessage arguments anySatisfy: [ :each | each isKindOf: BlockClosure ]) ifTrue: [
		self error: 'A remote collection cannot send ' , aMessage selector asString , ' to the peer: blocks cannot cross the wire. Iterate in this image (do:, collect:, select:, detect:, inject:into:) or use an explicit server-side operation.' ].
	^ super doesNotUnderstand: aMessage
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
PRCRemoteCollection >> noneSatisfy: aBlock [
	^ (self anySatisfy: aBlock) not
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
		ifFalse: [ self error: 'Invalid remote collection page size' ].
	pageSize := anInteger
]

{ #category : 'iterating' }
PRCRemoteCollection >> reject: aBlock [
	"Answer a local OrderedCollection of the elements that do not satisfy the block. The test runs in this image."
	| result |
	result := OrderedCollection new.
	self do: [ :each | (aBlock value: each) ifFalse: [ result add: each ] ].
	^ result
]

{ #category : 'iterating' }
PRCRemoteCollection >> reverseDo: aBlock [
	"Stream pages from the end toward the beginning and evaluate the block in this image. A concurrent target mutation can invalidate indexes."
	| index |
	index := self size.
	[ index > 0 ] whileTrue: [
		| page count start |
		count := pageSize min: index.
		page := self prcPageFrom: index - count + 1 count: count.
		start := page at: 'start'.
		(page at: 'items') reverseDo: aBlock.
		index := start - 1 ].
	^ self
]

{ #category : 'iterating' }
PRCRemoteCollection >> select: aBlock [
	"Answer a local OrderedCollection of the elements that satisfy the block. The test runs in this image."
	| result |
	result := OrderedCollection new.
	self do: [ :each | (aBlock value: each) ifTrue: [ result add: each ] ].
	^ result
]

{ #category : 'accessing' }
PRCRemoteCollection >> size [
	"Answer how many items the target collection currently holds. One round trip; a concurrent mutation may change it afterwards."

	^ self prcConnection invoke: self selector: #size arguments: #(  )
]

{ #category : 'enumerating' }
PRCRemoteCollection >> with: otherCollection do: twoArgBlock [
	"Evaluate twoArgBlock with corresponding elements from this collection and otherCollection."

	"(Array streamContents: [:stream | #(1 2 3) with: #(4 5 6) do: [:a :b | stream nextPut: (a + b)]]) >>> #(5 7 9)"
	| size |
	
	size := self size.
	otherCollection size = size ifFalse: [ SizeMismatch signal ].
	1 to: size do: [ :index |
		twoArgBlock 
			value: (self at: index)
			value: (otherCollection at: index) ]
]

{ #category : 'iterating' }
PRCRemoteCollection >> withIndexDo: aBlock [
	"Enumerate elements paired with their one-based index. 
	 Elements stream in pages and the block runs in this image."
	| index |
	index := 0.
	self do: [ :each |
		index := index + 1.
		aBlock value: each value: index ]
]
