"
Opt-in bounded page reads, installed automatically per connection. The owner reads a SequenceableCollection by one-based index and returns at most 128 items or 256 KiB of item payload per page. An application object becomes a reference only when its page is requested; scalar values are copied. Oversize individual copy values become references instead of making a page unbounded.

Target image:
    PRCServer new startOnPort: 9000.

Client image:
    view := remote collectionFor: (remote referenceFor: remoteArray).
    page := view pageFrom: 1 count: 128.
    page at: 'next'.

The initial size does not freeze collection membership. Use a separate snapshot when stable enumeration is needed.
"
Class {
	#name : 'PRCCollectionService',
	#superclass : 'Object',
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'dictionary' }
PRCCollectionService class >> dictionaryAt: parameters in: session [
	"Answer whether a key exists on the peer and, when it does, its value as one wire value. The found flag keeps a stored nil distinct from an absent key."
	| dictionary key codec prepared |
	dictionary := parameters at: 'receiver'.
	( dictionary isKindOf: Dictionary )
		ifFalse: [ PRCInvalidTargetError signal: 'Remote object is not a dictionary' ].
	key := parameters at: 'key'.
	( dictionary includesKey: key )
		ifFalse: [ ^ Dictionary newFrom: { 'found' -> false } ].
	codec := PRCMessagePackCodec new.
	prepared := self
		itemFor: ( dictionary at: key )
		in: session
		codec: codec
		availableBytes: self maxPageBytes.
	prepared ifNil: [ PRCWireValueError signal: 'Dictionary value exceeds the page byte limit' ].
	^ Dictionary newFrom: { 'found' -> true. 'value' -> prepared first }
]

{ #category : 'dictionary' }
PRCCollectionService class >> dictionaryEntryPage: parameters in: session [
	"Page key/value pairs so the client can run keysAndValuesDo: and friends locally."
	^ self
		dictionaryPage: parameters
		in: session
		prepare: [ :association :aSession :codec :availableBytes |
			| keyPart remaining valuePart |
			keyPart := self
				itemFor: association key
				in: aSession
				codec: codec
				availableBytes: availableBytes.
			keyPart ifNotNil: [
				remaining := availableBytes - keyPart second.
				valuePart := self
					itemFor: association value
					in: aSession
					codec: codec
					availableBytes: remaining.
				valuePart ifNotNil: [
					Array
						with: ( Array with: keyPart first with: valuePart first )
						with: keyPart second + valuePart second ] ] ]
]

{ #category : 'dictionary' }
PRCCollectionService class >> dictionaryPage: parameters in: session [
	"Page the values of a remote dictionary in the peer's association order."
	^ self
		dictionaryPage: parameters
		in: session
		prepare: [ :association :aSession :codec :availableBytes |
			self itemFor: association value
				in: aSession
				codec: codec
				availableBytes: availableBytes ]
]

{ #category : 'dictionary' }
PRCCollectionService class >> dictionaryPage: parameters in: session prepare: aBlock [
	"Slice a dictionary's associations into one bounded page. The caller decides how to encode an association; the envelope matches Collection.page so the client streams entries the same way."
	| dictionary start count size associations stop items index bytesUsed codec prepared |
	dictionary := parameters at: 'receiver'.
	( dictionary isKindOf: Dictionary )
		ifFalse: [ PRCInvalidTargetError signal: 'Remote object is not a dictionary' ].
	start := parameters at: 'start' ifAbsent: [ nil ].
	count := parameters at: 'count' ifAbsent: [ nil ].
	size := dictionary size.
	( start isInteger and: [ count isInteger and: [ count > 0
		and: [ start between: 1 and: size + 1 ] ] ] )
		ifFalse: [ PRCInvalidParametersError signal: 'Invalid dictionary page range' ].
	associations := dictionary associations.
	stop := ( start + ( count min: self maxPageItems ) - 1 ) min: size.
	items := OrderedCollection new.
	index := start.
	bytesUsed := 0.
	codec := PRCMessagePackCodec new.
	[ index <= stop ] whileTrue: [
		prepared := aBlock
			value: ( associations at: index )
			value: session
			value: codec
			value: self maxPageBytes - bytesUsed.
		prepared
			ifNil: [
				items isEmpty ifTrue: [ PRCWireValueError signal: 'Dictionary page item exceeds byte limit' ].
				stop := index - 1 ]
			ifNotNil: [ :encoded |
				items add: encoded first.
				bytesUsed := bytesUsed + encoded second.
				index := index + 1 ] ].
	^ Dictionary newFrom: {
		'items' -> items asArray.
		'start' -> start.
		'next' -> index.
		'size' -> size.
		'done' -> ( index > size ) }
]

{ #category : 'installation' }
PRCCollectionService class >> installOn: aDispatcher [
	aDispatcher register: 'Collection.page' withSessionDo: [ :parameters :session |
		self page: parameters in: session ].
	aDispatcher register: 'Dictionary.page' withSessionDo: [ :parameters :session |
		self dictionaryPage: parameters in: session ].
	aDispatcher register: 'Dictionary.entryPage' withSessionDo: [ :parameters :session |
		self dictionaryEntryPage: parameters in: session ].
	aDispatcher register: 'Dictionary.at' withSessionDo: [ :parameters :session |
		self dictionaryAt: parameters in: session ]
]

{ #category : 'paging' }
PRCCollectionService class >> itemFor: value in: session codec: codec availableBytes: available [
	"Estimate the size of a would-be reference before exporting the object, avoiding a pinned handle for an item that cannot fit. Re-encode the actual descriptor to enforce the budget."
	| encodedSize reference placeholder |
	(PRCObjectService isCopyValue: value) ifTrue: [
		encodedSize := [ (codec encode: value) size ]
			on: Error do: [ :ignored | self maxPageBytes + 1 ].
		encodedSize <= self maxPageBytes ifTrue: [
			encodedSize > available ifTrue: [ ^ nil ].
			^ { value. encodedSize } ] ].
	reference := (PRCRemoteObject isProxy: value)
		ifTrue: [ session referenceFor: value ]
		ifFalse: [ (value isKindOf: PRCReference) ifTrue: [ value ] ifFalse: [ nil ] ].
	reference ifNil: [
		placeholder := PRCReference
			session: session sessionId owner: session localEndpointId
			id: 16rFFFFFFFFFFFFFFFF
			metadata: (Dictionary newFrom: { 'className' -> (PRCRemoteObject localClassOf: value) name asString }).
		encodedSize := (codec encode: (placeholder asWireValueWithGeneration: 16rFFFFFFFFFFFFFFFF)) size.
		encodedSize > available ifTrue: [ ^ nil ].
		reference := session export: value ].
	encodedSize := (codec encode: (reference asWireValueWithGeneration: 16rFFFFFFFFFFFFFFFF)) size.
	encodedSize > available ifTrue: [ PRCWireValueError signal: 'Collection page item exceeds byte limit' ].
	^ { reference. encodedSize }
]

{ #category : 'accessing' }
PRCCollectionService class >> maxPageBytes [ ^ 262144
]

{ #category : 'accessing' }
PRCCollectionService class >> maxPageItems [ ^ 128
]

{ #category : 'paging' }
PRCCollectionService class >> page: parameters in: session [
	"Read at most the requested, per-page item count and byte budget. Return the actual next index because a byte-limited page can be shorter than requested."
	| identifier collection start count size stop items index bytesUsed codec prepared |
	collection := parameters at: 'receiver'.
	(collection isKindOf: SequenceableCollection)
		ifFalse: [ PRCInvalidTargetError signal: 'Remote object is not a sequenceable collection' ].
	start := parameters at: 'start' ifAbsent: [ nil ].
	count := parameters at: 'count' ifAbsent: [ nil ].
	size := collection size.
	(start isInteger and: [ count isInteger and: [ count > 0
		and: [ start between: 1 and: size + 1 ] ] ])
		ifFalse: [ PRCInvalidParametersError signal: 'Invalid collection page range' ].
	stop := (start + (count min: self maxPageItems) - 1) min: size.
	items := OrderedCollection new.
	index := start.
	bytesUsed := 0.
	codec := PRCMessagePackCodec new.
	[ index <= stop ] whileTrue: [
		prepared := self itemFor: (collection at: index)
			in: session codec: codec availableBytes: self maxPageBytes - bytesUsed.
		prepared ifNil: [
			items isEmpty ifTrue: [ PRCWireValueError signal: 'Collection page item exceeds byte limit' ].
			stop := index - 1 ] ifNotNil: [
			items add: prepared first.
			bytesUsed := bytesUsed + prepared second.
			index := index + 1 ] ].
	^ Dictionary newFrom: {
		'items' -> items asArray. 'start' -> start. 'next' -> index.
		'size' -> size. 'done' -> (index > size) }
]
