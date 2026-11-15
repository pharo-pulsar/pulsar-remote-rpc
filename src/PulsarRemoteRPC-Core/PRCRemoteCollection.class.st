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
PRCRemoteCollection class >> proxyProtocolSelectors [
	"Every local selector is proxy protocol: it shadows a message the remote collection could answer itself."
	^ #(addIfNotPresent:ifPresentDo: allPairsDo: allSatisfy: anySatisfy: asSortedCollection: at: at:ifAbsent: atRandom:weighting: atRandomWeighting: averageIfEmpty: collect: collect:as: collect:from:to: collect:into: collect:thenDo: collect:thenReject: collect:thenSelect: collectWithIndex: contains: count: detect: detect:ifFound: detect:ifFound:ifNone: detect:ifNone: detectIndex: detectIndex:ifNone: detectMax: detectMin: do: do:displayingProgress: do:displayingProgress:every: do:separatedBy: do:without: doWithIndex: doesNotUnderstand: fillFrom:with: findFirst: findLast: first flatCollect: flatCollect:as: flatCollectAsSet: fold: from:to:do: gather: groupByRuns: groupedBy: groupedBy:having: groupsOf:atATimeCollect: groupsOf:atATimeDo: ifEmpty: ifEmpty:ifNotEmpty: ifNotEmpty: inject:into: isEmpty isSortedBy: last max: maxValue: min: noneSatisfy: notEmpty overlappingPairsCollect: overlappingPairsDo: overlappingPairsWithIndexDo: pairsCollect: pairsDo: piecesCutWhere: piecesCutWhere:do: readStreamDo: reduce: reduceLeft: reduceRight: reject: reject:thenCollect: reject:thenDo: remove:ifAbsent: removeAllSuchThat: replace: reverseDo: reverseSortedAs: reverseWith:do: reverseWithIndexDo: select: select:thenCollect: select:thenDo: selectEvery: size sort: sorted: sortedAs: species sum: sum:ifEmpty: sumNumbers: with:collect: with:do: withIndexCollect: withIndexDo: withIndexSelect: writeStreamDo: )
]

{ #category : 'accessing' }
PRCRemoteCollection >> addIfNotPresent: anObject ifPresentDo: aBlock [
	"Add anObject when absent, otherwise evaluate aBlock; the block stays here."
	( self includes: anObject )
		ifTrue: [ aBlock value ]
		ifFalse: [ self add: anObject ].
	^ anObject
]

{ #category : 'enumerating' }
PRCRemoteCollection >> allPairsDo: twoArgBlock [
	"Evaluate twoArgBlock with every ordered pair of elements."
	| all |
	all := self prcLocalCollection.
	all do: [ :first | all do: [ :second | twoArgBlock value: first value: second ] ].
	^ self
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

{ #category : 'sorting' }
PRCRemoteCollection >> asSortedCollection: aSortBlock [
	"Answer a local SortedCollection over a snapshot."
	^ self prcLocalCollection asSortedCollection: aSortBlock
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

{ #category : 'sampling' }
PRCRemoteCollection >> atRandom: aRandom weighting: aBlock [
	"Weighted sampling needs every element; Pulsar keeps collection traversal local. Materialize a snapshot and sample it locally."
	^ ShouldNotImplement signalFor: #atRandom:weighting:
]

{ #category : 'sampling' }
PRCRemoteCollection >> atRandomWeighting: aBlock [
	"Weighted sampling needs every element; materialize a snapshot and sample it locally."
	^ ShouldNotImplement signalFor: #atRandomWeighting:
]

{ #category : 'math' }
PRCRemoteCollection >> averageIfEmpty: aBlock [
	"Answer the average of the elements, or the block result when empty."
	self ifEmpty: [ ^ aBlock value ].
	^ self average
]

{ #category : 'collecting' }
PRCRemoteCollection >> collect: aBlock [
	"Map every element through a block in this image. Elements stream in pages and the block never crosses the wire."
	^ self prcLocalSpecies streamContents: [ :stream |
		self do: [ :each | stream nextPut: ( aBlock value: each ) ] ]
]

{ #category : 'collecting' }
PRCRemoteCollection >> collect: aBlock as: aClass [
	"Collect into a local instance of aClass, like Collection>>collect:as:."
	| result |
	result := aClass new: self size.
	self do: [ :each | result add: ( aBlock value: each ) ].
	^ result
]

{ #category : 'collecting' }
PRCRemoteCollection >> collect: aBlock from: firstIndex to: lastIndex [
	"Collect only the elements inside the index range, in the mirroring local species."
	^ self prcLocalSpecies streamContents: [ :stream |
		self doWithIndex: [ :each :index |
			( index between: firstIndex and: lastIndex )
				ifTrue: [ stream nextPut: ( aBlock value: each ) ] ] ]
]

{ #category : 'collecting' }
PRCRemoteCollection >> collect: aBlock into: aCollection [
	"Fill aCollection with the block results and answer it."
	self do: [ :each | aCollection add: ( aBlock value: each ) ].
	^ aCollection
]

{ #category : 'collecting' }
PRCRemoteCollection >> collect: collectBlock thenDo: doBlock [
	"Evaluate doBlock with each collected value; no intermediate collection."
	self do: [ :each | doBlock value: ( collectBlock value: each ) ].
	^ self
]

{ #category : 'collecting' }
PRCRemoteCollection >> collect: collectBlock thenReject: rejectBlock [
	"Collect first, then drop the collected values that satisfy rejectBlock."
	^ ( self collect: collectBlock ) reject: rejectBlock
]

{ #category : 'collecting' }
PRCRemoteCollection >> collect: collectBlock thenSelect: selectBlock [
	"Collect first, then keep the collected values that satisfy selectBlock."
	^ ( self collect: collectBlock ) select: selectBlock
]

{ #category : 'collecting' }
PRCRemoteCollection >> collectWithIndex: aBlock [
	"Alias of withIndexCollect:."
	^ self withIndexCollect: aBlock
]

{ #category : 'enumerating' }
PRCRemoteCollection >> contains: aBlock [
	"For compatibility; prefer anySatisfy:."
	^ self anySatisfy: aBlock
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

{ #category : 'enumerating' }
PRCRemoteCollection >> detect: aBlock ifFound: foundBlock [
	"Cull the first matching element into foundBlock and answer self, like a local collection."
	self do: [ :each |
		( aBlock value: each ) ifTrue: [ foundBlock cull: each. ^ self ] ].
	^ self
]

{ #category : 'enumerating' }
PRCRemoteCollection >> detect: aBlock ifFound: foundBlock ifNone: noneBlock [
	"Cull the first matching element into foundBlock, or answer noneBlock."
	self do: [ :each |
		( aBlock value: each ) ifTrue: [ ^ foundBlock cull: each ] ].
	^ noneBlock value
]

{ #category : 'iterating' }
PRCRemoteCollection >> detect: aBlock ifNone: noneBlock [
	"Answer the first element satisfying the block, stopping the traversal at once. The test runs in this image."
	self do: [ :each | (aBlock value: each) ifTrue: [ ^ each ] ].
	^ noneBlock value
]

{ #category : 'enumerating' }
PRCRemoteCollection >> detectIndex: aBlock [
	"Answer the index of the first matching element; raise NotFound when nothing matches."
	^ self detectIndex: aBlock ifNone: [ NotFound signalFor: aBlock ]
]

{ #category : 'enumerating' }
PRCRemoteCollection >> detectIndex: aBlock ifNone: noneBlock [
	"Answer the index of the first matching element, or the block result."
	self doWithIndex: [ :each :index |
		( aBlock value: each ) ifTrue: [ ^ index ] ].
	^ noneBlock value
]

{ #category : 'enumerating' }
PRCRemoteCollection >> detectMax: aBlock [
	"Answer the element whose computed value is highest, or nil when empty."
	| best bestValue started |
	started := false.
	self do: [ :each |
		| value |
		value := aBlock value: each.
		( started and: [ value <= bestValue ] )
			ifFalse: [ best := each. bestValue := value. started := true ] ].
	^ best
]

{ #category : 'enumerating' }
PRCRemoteCollection >> detectMin: aBlock [
	"Answer the element whose computed value is lowest, or nil when empty."
	| best bestValue started |
	started := false.
	self do: [ :each |
		| value |
		value := aBlock value: each.
		( started and: [ value >= bestValue ] )
			ifFalse: [ best := each. bestValue := value. started := true ] ].
	^ best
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

{ #category : 'progress' }
PRCRemoteCollection >> do: aBlock displayingProgress: aStringOrBlock [
	"Progress display is a local UI concern; enumerate with do: and drive your own progress indicator."
	^ ShouldNotImplement signalFor: #do:displayingProgress:
]

{ #category : 'progress' }
PRCRemoteCollection >> do: aBlock displayingProgress: aStringOrBlock every: milliseconds [
	"Progress display is a local UI concern; enumerate with do: and drive your own progress indicator."
	^ ShouldNotImplement signalFor: #do:displayingProgress:every:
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

{ #category : 'enumerating' }
PRCRemoteCollection >> do: aBlock without: anItem [
	"Evaluate aBlock for the elements that are not equal to anItem."
	self do: [ :each | anItem = each ifFalse: [ aBlock value: each ] ].
	^ self
]

{ #category : 'iterating' }
PRCRemoteCollection >> doWithIndex: aBlock [
	"Enumerate elements paired with their one-based index. 
	 Elements stream in pages and the block runs in this image."
	
	^ self withIndexDo: aBlock
]

{ #category : 'proxy' }
PRCRemoteCollection >> doesNotUnderstand: aMessage [
	"Domain and mutation messages still run on the peer through the inherited proxy machinery. Messages carrying a block stay in this image: the peer cannot run a local closure and its non-local return would fail far from its home frame. Iterate with do:, collect:, select:, detect: or inject:into: here instead."
	(aMessage arguments anySatisfy: [ :each | each isKindOf: BlockClosure ]) ifTrue: [
		self error: 'A remote collection cannot send ' , aMessage selector asString , ' to the peer: blocks cannot cross the wire. Iterate in this image (do:, collect:, select:, detect:, inject:into:) or use an explicit server-side operation.' ].
	^ super doesNotUnderstand: aMessage
]

{ #category : 'accessing' }
PRCRemoteCollection >> fillFrom: aCollection with: aBlock [
	"Filling writes into the receiver. Collect locally (collect:as:) and forward explicit writes instead."
	^ ShouldNotImplement signalFor: #fillFrom:with:
]

{ #category : 'enumerating' }
PRCRemoteCollection >> findFirst: aBlock [
	"Answer the one-based index of the first element satisfying the block, or 0."
	self doWithIndex: [ :each :index |
		( aBlock value: each ) ifTrue: [ ^ index ] ].
	^ 0
]

{ #category : 'enumerating' }
PRCRemoteCollection >> findLast: aBlock [
	"Answer the one-based index of the last element satisfying the block, or 0."
	| index |
	index := self size.
	self reverseDo: [ :each |
		( aBlock value: each ) ifTrue: [ ^ index ].
		index := index - 1 ].
	^ 0
]

{ #category : 'accessing' }
PRCRemoteCollection >> first [
	"Answer the current first item, or fail when the target collection is empty."
	self isEmpty ifTrue: [ self error: 'Cannot answer the first element of an empty collection' ].
	^ self at: 1
]

{ #category : 'collecting' }
PRCRemoteCollection >> flatCollect: aBlock [
	"Flatten one level into the mirroring local species; use flatCollect:as: for another species."
	^ self prcLocalSpecies streamContents: [ :stream |
		self do: [ :each |
			( aBlock value: each ) do: [ :inner | stream nextPut: inner ] ] ]
]

{ #category : 'collecting' }
PRCRemoteCollection >> flatCollect: aBlock as: aClass [
	"Evaluate aBlock per element, flatten one level, and collect into aClass."
	| result |
	result := OrderedCollection new: self size.
	self do: [ :each |
		( aBlock value: each ) do: [ :inner | result add: inner ] ].
	^ aClass withAll: result
]

{ #category : 'collecting' }
PRCRemoteCollection >> flatCollectAsSet: aBlock [
	^ self flatCollect: aBlock as: Set
]

{ #category : 'folding' }
PRCRemoteCollection >> fold: binaryBlock [
	"Alias of reduce:."
	^ self reduce: binaryBlock
]

{ #category : 'enumerating' }
PRCRemoteCollection >> from: start to: stop do: aBlock [
	"Evaluate aBlock for the elements inside the index range."
	self doWithIndex: [ :each :index |
		( index between: start and: stop ) ifTrue: [ aBlock value: each ] ].
	^ self
]

{ #category : 'enumerating' }
PRCRemoteCollection >> gather: aBlock [
	"Compatibility alias of flatCollect:."
	^ self flatCollect: aBlock
]

{ #category : 'collecting' }
PRCRemoteCollection >> groupByRuns: aBlock [
	"Answer consecutive runs of elements that evaluate to the same key, in the mirroring local species."
	| runs current previous started |
	runs := OrderedCollection new.
	current := OrderedCollection new.
	started := false.
	self do: [ :each |
		| key |
		key := aBlock value: each.
		( started and: [ key ~= previous ] ) ifTrue: [
			runs add: current.
			current := OrderedCollection new ].
		current add: each.
		previous := key.
		started := true ].
	current isEmpty ifFalse: [ runs add: current ].
	^ self prcLocalCollectionFrom:
		( runs collect: [ :run | self prcLocalCollectionFrom: run ] )
]

{ #category : 'collecting' }
PRCRemoteCollection >> groupedBy: aBlock [
	"Answer a local OrderedDictionary of keys to collections of elements in the mirroring local species."
	| groups |
	groups := OrderedDictionary new.
	self do: [ :each |
		( groups at: ( aBlock value: each ) ifAbsentPut: [ OrderedCollection new ] )
			add: each ].
	self prcLocalSpecies == OrderedCollection ifFalse: [
		groups associationsDo: [ :association |
			association value: ( self prcLocalCollectionFrom: association value ) ] ].
	^ groups
]

{ #category : 'collecting' }
PRCRemoteCollection >> groupedBy: aBlock having: aSelectionBlock [
	"Answer the groups whose local collection satisfies aSelectionBlock."
	^ ( self groupedBy: aBlock ) select: aSelectionBlock
]

{ #category : 'collecting' }
PRCRemoteCollection >> groupsOf: n atATimeCollect: aBlock [
	"Collect the block results for elements taken n at a time, ignoring leftovers."
	| result group |
	result := OrderedCollection new.
	group := OrderedCollection new.
	self do: [ :each |
		group add: each.
		group size = n ifTrue: [
			result add: ( aBlock numArgs = 1
				ifTrue: [ aBlock value: group asArray ]
				ifFalse: [ aBlock valueWithArguments: group asArray ] ).
			group := OrderedCollection new ] ].
	^ self prcLocalCollectionFrom: result
]

{ #category : 'enumerating' }
PRCRemoteCollection >> groupsOf: n atATimeDo: aBlock [
	"Evaluate aBlock with elements taken n at a time, ignoring leftovers. A one-argument block receives an Array."
	| group |
	group := OrderedCollection new.
	self do: [ :each |
		group add: each.
		group size = n ifTrue: [
			aBlock numArgs = 1
				ifTrue: [ aBlock value: group asArray ]
				ifFalse: [ aBlock valueWithArguments: group asArray ].
			group := OrderedCollection new ] ].
	^ self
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

{ #category : 'enumerating' }
PRCRemoteCollection >> isSortedBy: aBlock [
	"Answer whether consecutive elements satisfy the comparison block."
	| previous started |
	started := false.
	self do: [ :each |
		started ifTrue: [
			( aBlock value: previous value: each ) ifFalse: [ ^ false ] ].
		previous := each.
		started := true ].
	^ true
]

{ #category : 'accessing' }
PRCRemoteCollection >> last [
	"Answer the current last item, or fail when the target collection is empty."
	self isEmpty ifTrue: [ self error: 'Cannot answer the last element of an empty collection' ].
	^ self at: self size
]

{ #category : 'math' }
PRCRemoteCollection >> max: aSelectorOrOneArgBlock [
	"Answer the maximum of the computed values, like SequenceableCollection."
	^ ( self collect: aSelectorOrOneArgBlock ) max
]

{ #category : 'math' }
PRCRemoteCollection >> maxValue: aBlock [
	"Answer the highest computed value, or raise on an empty receiver."
	| best started |
	started := false.
	self do: [ :each |
		| value |
		value := aBlock value: each.
		best := started ifTrue: [ best max: value ] ifFalse: [ value ].
		started := true ].
	started ifFalse: [ ^ Error signal: 'Cannot compute maxValue: of an empty collection' ].
	^ best
]

{ #category : 'math' }
PRCRemoteCollection >> min: aSelectorOrOneArgBlock [
	"Answer the minimum of the computed values, like SequenceableCollection."
	^ ( self collect: aSelectorOrOneArgBlock ) min
]

{ #category : 'testing' }
PRCRemoteCollection >> noneSatisfy: aBlock [
	^ (self anySatisfy: aBlock) not
]

{ #category : 'testing' }
PRCRemoteCollection >> notEmpty [
	^ self size > 0
]

{ #category : 'collecting' }
PRCRemoteCollection >> overlappingPairsCollect: aBlock [
	"Collect the block results for each adjacent pair."
	| result previous started |
	result := OrderedCollection new.
	started := false.
	self do: [ :each |
		started ifTrue: [ result add: ( aBlock value: previous value: each ) ].
		previous := each.
		started := true ].
	^ self prcLocalCollectionFrom: result
]

{ #category : 'enumerating' }
PRCRemoteCollection >> overlappingPairsDo: aBlock [
	"Evaluate aBlock with each adjacent pair of elements."
	| previous started |
	started := false.
	self do: [ :each |
		started ifTrue: [ aBlock value: previous value: each ].
		previous := each.
		started := true ].
	^ self
]

{ #category : 'enumerating' }
PRCRemoteCollection >> overlappingPairsWithIndexDo: aBlock [
	"Evaluate aBlock with each adjacent pair and the one-based pair index."
	| previous started index |
	started := false.
	index := 0.
	self do: [ :each |
		started ifTrue: [ aBlock value: previous value: each value: index ].
		previous := each.
		started := true.
		index := index + 1 ].
	^ self
]

{ #category : 'collecting' }
PRCRemoteCollection >> pairsCollect: aBlock [
	"Collect the block results for elements taken two at a time; an odd last element is ignored."
	| result previous started |
	result := OrderedCollection new.
	started := false.
	self do: [ :each |
		started
			ifTrue: [
				result add: ( aBlock value: previous value: each ).
				started := false ]
			ifFalse: [ previous := each. started := true ] ].
	^ self prcLocalCollectionFrom: result
]

{ #category : 'enumerating' }
PRCRemoteCollection >> pairsDo: aBlock [
	"Evaluate aBlock with elements taken two at a time; an odd last element is ignored."
	| previous started |
	started := false.
	self do: [ :each |
		started
			ifTrue: [ aBlock value: previous value: each. started := false ]
			ifFalse: [ previous := each. started := true ] ].
	^ self
]

{ #category : 'collecting' }
PRCRemoteCollection >> piecesCutWhere: aBinaryBlock [
	"Cut the receiver where the block is true for adjacent elements; answer pieces in the mirroring local species."
	| pieces current previous started |
	pieces := OrderedCollection new.
	current := OrderedCollection new.
	started := false.
	self do: [ :each |
		started ifTrue: [
			( aBinaryBlock value: previous value: each ) ifTrue: [
				pieces add: current.
				current := OrderedCollection new ] ].
		current add: each.
		previous := each.
		started := true ].
	current isEmpty ifFalse: [ pieces add: current ].
	^ self prcLocalCollectionFrom:
		( pieces collect: [ :piece | self prcLocalCollectionFrom: piece ] )
]

{ #category : 'enumerating' }
PRCRemoteCollection >> piecesCutWhere: aBinaryBlock do: pieceBlock [
	"Evaluate pieceBlock with each piece produced by cutting at adjacent-element boundaries."
	( self piecesCutWhere: aBinaryBlock ) do: [ :piece | pieceBlock value: piece ].
	^ self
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

{ #category : 'streams' }
PRCRemoteCollection >> readStreamDo: aBlock [
	"Evaluate aBlock with a read stream over a local snapshot of the remote elements."
	^ self prcLocalCollection readStreamDo: aBlock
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

{ #category : 'folding' }
PRCRemoteCollection >> reduceLeft: aBlock [
	"Variadic left fold: materialize and delegate to the local implementation so multi-argument blocks behave exactly as they do locally."
	^ self prcLocalCollection reduceLeft: aBlock
]

{ #category : 'folding' }
PRCRemoteCollection >> reduceRight: aBlock [
	"Variadic right fold: materialize and delegate to the local implementation."
	^ self prcLocalCollection reduceRight: aBlock
]

{ #category : 'collecting' }
PRCRemoteCollection >> reject: aBlock [
	"Answer the elements that do not satisfy the block, in the local species that mirrors the remote class."
	^ self prcLocalSpecies streamContents: [ :stream |
		self do: [ :each | ( aBlock value: each ) ifFalse: [ stream nextPut: each ] ] ]
]

{ #category : 'collecting' }
PRCRemoteCollection >> reject: rejectBlock thenCollect: collectBlock [
	"One pass: drop matching elements and collect the rest."
	| result |
	result := OrderedCollection new.
	self do: [ :each |
		( rejectBlock value: each ) ifFalse: [ result add: ( collectBlock value: each ) ] ].
	^ result
]

{ #category : 'collecting' }
PRCRemoteCollection >> reject: rejectBlock thenDo: doBlock [
	"One pass: evaluate doBlock for the elements that are not rejected."
	self do: [ :each | ( rejectBlock value: each ) ifFalse: [ doBlock value: each ] ].
	^ self
]

{ #category : 'accessing' }
PRCRemoteCollection >> remove: anObject ifAbsent: aBlock [
	"Remove one occurrence on the peer, or answer the block result when absent."
	( self includes: anObject ) ifFalse: [ ^ aBlock value ].
	^ self remove: anObject
]

{ #category : 'accessing' }
PRCRemoteCollection >> removeAllSuchThat: aBlock [
	"Bulk removal by predicate would need a block on the peer. Remove selected elements explicitly instead."
	^ ShouldNotImplement signalFor: #removeAllSuchThat:
]

{ #category : 'accessing' }
PRCRemoteCollection >> replace: aBlock [
	"Replacing elements in place would rewrite the peer collection through a block. Build a local replacement and forward explicit writes."
	^ ShouldNotImplement signalFor: #replace:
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

{ #category : 'sorting' }
PRCRemoteCollection >> reverseSortedAs: aSortBlockOrSymbol [
	"Answer a local reverse-sorted SortedCollection over a snapshot."
	^ self prcLocalCollection reverseSortedAs: aSortBlockOrSymbol
]

{ #category : 'enumerating' }
PRCRemoteCollection >> reverseWith: aCollection do: aBlock [
	"Evaluate aBlock with corresponding elements of both collections, from the end."
	| other index |
	other := ( PRCRemoteObject isProxy: aCollection )
		ifTrue: [ aCollection prcLocalCollection ]
		ifFalse: [ aCollection ].
	other size = self size ifFalse: [ SizeMismatch signal ].
	index := self size.
	self reverseDo: [ :each |
		aBlock value: each value: ( other at: index ).
		index := index - 1 ].
	^ self
]

{ #category : 'enumerating' }
PRCRemoteCollection >> reverseWithIndexDo: aBlock [
	"Evaluate aBlock with each element, from the end, and its one-based index."
	| index |
	index := self size.
	self reverseDo: [ :each |
		aBlock value: each value: index.
		index := index - 1 ].
	^ self
]

{ #category : 'collecting' }
PRCRemoteCollection >> select: aBlock [
	"Answer the elements that satisfy the block, in the local species that mirrors the remote class."
	^ self prcLocalSpecies streamContents: [ :stream |
		self do: [ :each | ( aBlock value: each ) ifTrue: [ stream nextPut: each ] ] ]
]

{ #category : 'collecting' }
PRCRemoteCollection >> select: selectBlock thenCollect: collectBlock [
	"One pass: keep matching elements and collect their mapped values."
	| result |
	result := OrderedCollection new.
	self do: [ :each |
		( selectBlock value: each ) ifTrue: [ result add: ( collectBlock value: each ) ] ].
	^ result
]

{ #category : 'collecting' }
PRCRemoteCollection >> select: selectBlock thenDo: doBlock [
	"One pass: evaluate doBlock for matching elements only."
	self do: [ :each | ( selectBlock value: each ) ifTrue: [ doBlock value: each ] ].
	^ self
]

{ #category : 'enumerating' }
PRCRemoteCollection >> selectEvery: aBlock [
	"Select elements whose one-based index satisfies the block."
	^ self prcLocalSpecies streamContents: [ :stream |
		self doWithIndex: [ :each :index |
			( aBlock value: index ) ifTrue: [ stream nextPut: each ] ] ]
]

{ #category : 'accessing' }
PRCRemoteCollection >> size [
	"Answer how many items the target collection currently holds. One round trip; a concurrent mutation may change it afterwards."

	^ self prcConnection invoke: self selector: #size arguments: #(  )
]

{ #category : 'sorting' }
PRCRemoteCollection >> sort: aSortBlock [
	"Sorting in place would rewrite the peer collection through a block that cannot cross the wire. Sort a local snapshot instead."
	^ ShouldNotImplement signalFor: #sort:
]

{ #category : 'sorting' }
PRCRemoteCollection >> sorted: aSortBlock [
	"Answer a locally sorted collection in the mirroring species; the remote collection stays untouched."
	^ self prcLocalCollection sorted: aSortBlock
]

{ #category : 'sorting' }
PRCRemoteCollection >> sortedAs: aSortBlockOrSymbol [
	"Answer a local SortedCollection over a snapshot of the remote elements."
	^ self prcLocalCollection sortedAs: aSortBlockOrSymbol
]

{ #category : 'accessing' }
PRCRemoteCollection >> species [
	"Answer the local class that mirrors the remote collection's own class."
	^ self prcLocalSpecies
]

{ #category : 'math' }
PRCRemoteCollection >> sum: aBlock [
	^ self sum: aBlock ifEmpty: [ 0 ]
]

{ #category : 'math' }
PRCRemoteCollection >> sum: aBlock ifEmpty: anEmptySumBlock [
	"Sum the computed values without assuming an additive zero exists."
	| sum started |
	started := false.
	self do: [ :each |
		| value |
		value := aBlock value: each.
		sum := started ifTrue: [ sum + value ] ifFalse: [ value ].
		started := true ].
	started ifFalse: [ ^ anEmptySumBlock value ].
	^ sum
]

{ #category : 'math' }
PRCRemoteCollection >> sumNumbers: aBlock [
	"Sum the computed numbers with zero as the empty answer."
	^ self inject: 0 into: [ :sum :each | sum + ( aBlock value: each ) ]
]

{ #category : 'collecting' }
PRCRemoteCollection >> with: otherCollection collect: twoArgBlock [
	"Collect the block results while pairing with otherCollection, snapshotted locally."
	| other result index |
	other := ( PRCRemoteObject isProxy: otherCollection )
		ifTrue: [ otherCollection prcLocalCollection ]
		ifFalse: [ otherCollection ].
	other size = self size ifFalse: [ SizeMismatch signal ].
	result := OrderedCollection new.
	index := 0.
	self do: [ :each |
		index := index + 1.
		result add: ( twoArgBlock value: each value: ( other at: index ) ) ].
	^ self prcLocalCollectionFrom: result
]

{ #category : 'enumerating' }
PRCRemoteCollection >> with: otherCollection do: twoArgBlock [
	"Evaluate twoArgBlock with corresponding elements. The other collection is snapshotted locally so pairs are zipped without a round trip per element."
	| other index |
	other := ( PRCRemoteObject isProxy: otherCollection )
		ifTrue: [ otherCollection prcLocalCollection ]
		ifFalse: [ otherCollection ].
	other size = self size ifFalse: [ SizeMismatch signal ].
	index := 0.
	self do: [ :each |
		index := index + 1.
		twoArgBlock value: each value: ( other at: index ) ].
	^ self
]

{ #category : 'collecting' }
PRCRemoteCollection >> withIndexCollect: aBlock [
	"Collect the block results, passing each element and its one-based index."
	^ self prcLocalSpecies streamContents: [ :stream |
		self doWithIndex: [ :each :index |
			stream nextPut: ( aBlock value: each value: index ) ] ]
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

{ #category : 'collecting' }
PRCRemoteCollection >> withIndexSelect: aBlock [
	"Keep the elements for which the block, given the element and its index, is true."
	^ self prcLocalSpecies streamContents: [ :stream |
		self doWithIndex: [ :each :index |
			( aBlock value: each value: index ) ifTrue: [ stream nextPut: each ] ] ]
]

{ #category : 'streams' }
PRCRemoteCollection >> writeStreamDo: aBlock [
	"Writing would rewrite the peer collection. Use readStreamDo: for a snapshot, or forward an explicit mutation."
	^ ShouldNotImplement signalFor: #writeStreamDo:
]
