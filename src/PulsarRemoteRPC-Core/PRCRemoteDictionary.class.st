"
The proxy form a Dictionary owned by the peer image of a Pulsar RPC connection takes, including IdentityDictionary and its subclasses.

It is a PRCRemoteCollection because it streams pages and runs every block in this image, but it does not page by index: key lookup is one atomic peer operation and entry traversal pages key/value pairs. at:ifAbsent: answers from the peer with an explicit found flag, so a key stored with nil stays distinct from an absent key, and the absent block runs here. keysAndValuesDo:, keysDo:, valuesDo: and associationsDo: stream pairs; keys, values and associations answer local Arrays. collect:, select: and reject: answer a local Dictionary, like a local Dictionary does.

Mutation is forwarded because it carries no block: at:put:, removeKey:, add: and at:ifAbsentPut: change the peer dictionary. Index-only messages (first, last, reverseDo:, with:do:, withIndexDo:, doWithIndex:) are not part of the dictionary protocol and signal ShouldNotImplement, matching that a local Dictionary does not understand them either.

```smalltalk
""Owning image: a service exports a dictionary""
server dispatcher register: 'settings' withSessionDo: [ :ignored :session |
	session export: (Dictionary newFrom: { #width -> 640. #height -> 480 }) ].

""Client image: lookup is one round trip, traversal runs locally""
settings := client proxyFor: (client call: 'settings' with: nil timeoutMilliseconds: 3000).
settings at: #width.                                   ""=> 640""
settings at: #missing ifAbsent: [ 0 ].                 ""=> 0, block runs here""
settings keysAndValuesDo: [ :key :value | ... ].       ""=> pairs stream in pages""
settings associationsSelect: [ :each | true ].         ""=> error: blocks cannot be sent""
```

Pages are served by PRCCollectionService through Dictionary.page, Dictionary.entryPage and Dictionary.at. Because a page rebuilds the peer's associations, each page costs O(n) on the owner; that is fine for debugger-sized dictionaries. Iteration is not atomic: a concurrent mutation in the peer can change membership between pages.

See PRCRemoteCollection for the ordered counterpart.
"
Class {
	#name : 'PRCRemoteDictionary',
	#superclass : 'PRCRemoteCollection',
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'testing' }
PRCRemoteDictionary class >> isDictionaryClassNamed: aString [
	"Dictionary and IdentityDictionary share the protocol this proxy understands; both always travel as references because their contents cannot be literal-closed beyond the copy budget."
	^ aString = 'Dictionary' or: [ aString = 'IdentityDictionary' ]
]

{ #category : 'proxy protocol' }
PRCRemoteDictionary class >> prcSupportsBlockDelegation [
	"A dictionary traversal enumerates values, so block messages without an explicit dictionary implementation cannot be delegated safely."
	^ false
]

{ #category : 'proxy protocol' }
PRCRemoteDictionary class >> proxyProtocolSelectors [
	"Every local selector is proxy protocol: it shadows a message the remote collection could answer itself."
	^ super proxyProtocolSelectors , #(add: associations associationsDo: at: at:ifAbsent: at:ifAbsentPut: at:ifPresent: at:put: collect: collect:thenReject: collect:thenSelect: doWithIndex: errorKeyNotFound: first includesKey: keys keysAndValuesDo: keysDo: last reject: reject:thenCollect: removeKey: removeKey:ifAbsent: reverseDo: select: select:thenCollect: values valuesDo: with:do: withIndexDo: )
]

{ #category : 'accessing' }
PRCRemoteDictionary >> add: anAssociation [
	"Store the association's key and value on the peer and answer the association."
	self at: anAssociation key put: anAssociation value.
	^ anAssociation
]

{ #category : 'collections' }
PRCRemoteDictionary >> associations [
	"Answer an Array of associations, like a local Dictionary."
	^ Array streamContents: [ :stream | self associationsDo: [ :each | stream nextPut: each ] ]
]

{ #category : 'enumerating' }
PRCRemoteDictionary >> associationsDo: aBlock [
	^ self prcDoEntries: [ :key :value | aBlock value: ( Association key: key value: value ) ]
]

{ #category : 'accessing' }
PRCRemoteDictionary >> at: aKey [
	"Answer the value for aKey, like a local Dictionary. Signal KeyNotFound when the key is absent."
	^ self at: aKey ifAbsent: [ self errorKeyNotFound: aKey ]
]

{ #category : 'accessing' }
PRCRemoteDictionary >> at: aKey ifAbsent: aBlock [
	"One atomic peer lookup. The block runs here when the key is absent, which is also how a stored nil stays distinct from a missing key."
	| response |
	response := self prcLookupKey: aKey.
	( response at: 'found' ) ifTrue: [ ^ response at: 'value' ].
	^ aBlock value
]

{ #category : 'accessing' }
PRCRemoteDictionary >> at: aKey ifAbsentPut: aBlock [
	"Answer the current value, or store the result of evaluating aBlock here when the key is missing."
	| response |
	response := self prcLookupKey: aKey.
	( response at: 'found' ) ifTrue: [ ^ response at: 'value' ].
	^ self at: aKey put: aBlock value
]

{ #category : 'accessing' }
PRCRemoteDictionary >> at: aKey ifPresent: aBlock [
	"Evaluate aBlock with the value when the key exists; answer nil otherwise."
	| response |
	response := self prcLookupKey: aKey.
	( response at: 'found' ) ifFalse: [ ^ nil ].
	^ aBlock value: ( response at: 'value' )
]

{ #category : 'accessing' }
PRCRemoteDictionary >> at: aKey put: anObject [
	"Store anObject on the peer and answer anObject, like a local Dictionary. Non-copy values travel as one reference, so aliasing survives."
	self prcConnection
		invoke: self
		selector: #at:put:
		arguments: ( Array with: aKey with: anObject ).
	^ anObject
]

{ #category : 'mapping' }
PRCRemoteDictionary >> collect: aBlock [
	"Answer a local Dictionary with the same keys and the block results as values, like a local Dictionary."
	| result |
	result := Dictionary new.
	self keysAndValuesDo: [ :key :value | result at: key put: ( aBlock value: value ) ].
	^ result
]

{ #category : 'mapping' }
PRCRemoteDictionary >> collect: collectBlock thenReject: rejectBlock [
	"Keep dictionary results: collect the values, then reject them."
	^ ( self collect: collectBlock ) reject: rejectBlock
]

{ #category : 'mapping' }
PRCRemoteDictionary >> collect: collectBlock thenSelect: selectBlock [
	"Keep dictionary results: collect the values, then select them."
	^ ( self collect: collectBlock ) select: selectBlock
]

{ #category : 'unsupported' }
PRCRemoteDictionary >> doWithIndex: aBlock [
	"Dictionaries have no positional index; use keysAndValuesDo: instead."
	^ ShouldNotImplement signalFor: #doWithIndex:
]

{ #category : 'accessing' }
PRCRemoteDictionary >> errorKeyNotFound: aKey [
	^ KeyNotFound signalFor: aKey
]

{ #category : 'unsupported' }
PRCRemoteDictionary >> first [
	"Dictionaries have no index-based first element; a local Dictionary does not understand this either."
	^ ShouldNotImplement signalFor: #first
]

{ #category : 'accessing' }
PRCRemoteDictionary >> includesKey: aKey [
	"Answer whether the peer dictionary has aKey; no block crosses the wire."
	^ self prcConnection
		invoke: self
		selector: #includesKey:
		arguments: ( Array with: aKey )
]

{ #category : 'collections' }
PRCRemoteDictionary >> keys [
	"Answer an Array of keys, like a local Dictionary."
	^ Array streamContents: [ :stream | self keysDo: [ :key | stream nextPut: key ] ]
]

{ #category : 'enumerating' }
PRCRemoteDictionary >> keysAndValuesDo: aBlock [
	"Evaluate aBlock with each key and value. Entries stream in pages and the block runs here."
	^ self prcDoEntries: [ :key :value | aBlock value: key value: value ]
]

{ #category : 'enumerating' }
PRCRemoteDictionary >> keysDo: aBlock [
	^ self prcDoEntries: [ :key :value | aBlock value: key ]
]

{ #category : 'unsupported' }
PRCRemoteDictionary >> last [
	"Dictionaries have no index-based last element; a local Dictionary does not understand this either."
	^ ShouldNotImplement signalFor: #last
]

{ #category : 'enumerating' }
PRCRemoteDictionary >> prcDoEntries: aBlock [
	"Shared entry traversal: fix the initial size, advance by the server-returned next index, and evaluate the block here. A concurrent mutation can change membership between pages."
	| next last page |
	next := 1.
	last := self size.
	[ next <= last ] whileTrue: [
		page := self prcEntryPageFrom: next count: ( self prcPageSize min: last - next + 1 ).
		( page at: 'items' ) do: [ :pair |
			aBlock value: ( pair at: 1 ) value: ( pair at: 2 ) ].
		next := page at: 'next' ].
	^ self
]

{ #category : 'paging' }
PRCRemoteDictionary >> prcEntryPageFrom: start count: count [
	"Fetch one bounded page of key/value pairs."
	| response |
	self prcConnection validateRemoteReference: self prcReference.
	response := self prcConnection
		call: 'Dictionary.entryPage'
		with: ( Dictionary newFrom: { 'receiver' -> self prcReference. 'start' -> start. 'count' -> count } )
		timeoutMilliseconds: 3000.
	response at: 'items' put: ( ( response at: 'items' ) collect: [ :pair |
		Array
			with: ( self prcConnection objectFor: ( pair at: 1 ) )
			with: ( self prcConnection objectFor: ( pair at: 2 ) ) ] ).
	^ response
]

{ #category : 'paging' }
PRCRemoteDictionary >> prcLocalSpecies [
	"Answer the local class used when a dictionary traversal is materialized. A dictionary proxy enumerates values, so it has no sequenceable species to mirror."
	^ OrderedCollection
]

{ #category : 'paging' }
PRCRemoteDictionary >> prcLookupKey: aKey [
	"Atomic peer lookup: answer a local map with found and, when present, the value."
	| response |
	self prcConnection validateRemoteReference: self prcReference.
	response := self prcConnection
		call: 'Dictionary.at'
		with: ( Dictionary newFrom: { 'receiver' -> self prcReference. 'key' -> aKey } )
		timeoutMilliseconds: 3000.
	( response at: 'found' ) ifTrue: [
		response at: 'value' put: ( self prcConnection objectFor: ( response at: 'value' ) ) ].
	^ response
]

{ #category : 'paging' }
PRCRemoteDictionary >> prcPageFrom: start count: count [
	"Fetch one bounded page of values; inherited do: and the block combinators then work unchanged."
	| response |
	self prcConnection validateRemoteReference: self prcReference.
	response := self prcConnection
		call: 'Dictionary.page'
		with: ( Dictionary newFrom: { 'receiver' -> self prcReference. 'start' -> start. 'count' -> count } )
		timeoutMilliseconds: 3000.
	response at: 'items' put: ( ( response at: 'items' ) collect: [ :item |
		self prcConnection objectFor: item ] ).
	^ response
]

{ #category : 'mapping' }
PRCRemoteDictionary >> reject: aBlock [
	"Answer a local Dictionary without the associations whose values satisfy the block."
	| result |
	result := Dictionary new.
	self keysAndValuesDo: [ :key :value |
		( aBlock value: value ) ifFalse: [ result at: key put: value ] ].
	^ result
]

{ #category : 'mapping' }
PRCRemoteDictionary >> reject: rejectBlock thenCollect: collectBlock [
	"Keep dictionary results: reject entries by value, then map the rest."
	^ ( self reject: rejectBlock ) collect: collectBlock
]

{ #category : 'accessing' }
PRCRemoteDictionary >> removeKey: aKey [
	"Remove aKey on the peer and answer the removed value."
	^ self prcConnection
		invoke: self
		selector: #removeKey:
		arguments: ( Array with: aKey )
]

{ #category : 'accessing' }
PRCRemoteDictionary >> removeKey: aKey ifAbsent: aBlock [
	"Remove aKey when present; otherwise answer the block result. The block stays here."
	( self includesKey: aKey ) ifFalse: [ ^ aBlock value ].
	^ self removeKey: aKey
]

{ #category : 'unsupported' }
PRCRemoteDictionary >> reverseDo: aBlock [
	"Dictionaries have no indexed reverse traversal; use keysAndValuesDo: and order the keys here."
	^ ShouldNotImplement signalFor: #reverseDo:
]

{ #category : 'mapping' }
PRCRemoteDictionary >> select: aBlock [
	"Answer a local Dictionary with the associations whose values satisfy the block."
	| result |
	result := Dictionary new.
	self keysAndValuesDo: [ :key :value |
		( aBlock value: value ) ifTrue: [ result at: key put: value ] ].
	^ result
]

{ #category : 'mapping' }
PRCRemoteDictionary >> select: selectBlock thenCollect: collectBlock [
	"Keep dictionary results: select entries by value, then map their values."
	^ ( self select: selectBlock ) collect: collectBlock
]

{ #category : 'collections' }
PRCRemoteDictionary >> values [
	"Answer an Array of values, like a local Dictionary."
	^ Array streamContents: [ :stream | self valuesDo: [ :value | stream nextPut: value ] ]
]

{ #category : 'enumerating' }
PRCRemoteDictionary >> valuesDo: aBlock [
	^ self prcDoEntries: [ :key :value | aBlock value: value ]
]

{ #category : 'unsupported' }
PRCRemoteDictionary >> with: otherCollection do: aBlock [
	"Dictionaries are not sequences; a local Dictionary does not understand this either."
	^ ShouldNotImplement signalFor: #with:do:
]

{ #category : 'unsupported' }
PRCRemoteDictionary >> withIndexDo: aBlock [
	"Dictionaries have no positional index; use keysAndValuesDo: instead."
	^ ShouldNotImplement signalFor: #withIndexDo:
]
