"Explicit lazy access to an exported SequenceableCollection. No page cache is retained."
Class {
	#name : #PRCRemoteCollection,
	#superclass : #PRCRemoteObject,
	#instVars : [ 'pageSize' ],
	#category : #'PulsarRemoteRPC-Collections',
	#package : #PulsarRemoteRPC
}

{ #category : #initialization }
PRCRemoteCollection >> initializeOn: aConnection reference: aReference [
	super initializeOn: aConnection reference: aReference.
	pageSize := 128.
	^ self
]

{ #category : #accessing }
PRCRemoteCollection >> pageSize: anInteger [
	(anInteger isInteger and: [ anInteger between: 1 and: 128 ])
		ifFalse: [ self error: 'Invalid remote collection page size' ].
	pageSize := anInteger
]

{ #category : #accessing }
PRCRemoteCollection >> size [
	^ self send: #size withArguments: #() timeoutMilliseconds: 3000
]

{ #category : #accessing }
PRCRemoteCollection >> at: anIndex [
	| page |
	page := self pageFrom: anIndex count: 1.
	(page at: 'items') isEmpty ifTrue: [ self error: 'Index out of bounds' ].
	^ (page at: 'items') first
]

{ #category : #paging }
PRCRemoteCollection >> pageFrom: start count: count [
	| parameters response items |
	connection validateRemoteReference: reference.
	parameters := Dictionary newFrom: {
		'session' -> reference sessionId. 'owner' -> reference ownerId.
		'target' -> reference identifier. 'start' -> start. 'count' -> count }.
	response := connection call: 'Collection.page' with: parameters timeoutMilliseconds: 3000.
	items := (response at: 'items') collect: [ :item |
		(item isKindOf: PRCReference)
			ifTrue: [ connection proxyFor: item ]
			ifFalse: [ item ] ].
	response at: 'items' put: items.
	^ response
]

{ #category : #enumerating }
PRCRemoteCollection >> do: aBlock [
	| next last page |
	next := 1.
	last := self size.
	[ next <= last ] whileTrue: [
		page := self pageFrom: next count: (pageSize min: last - next + 1).
		(page at: 'items') do: aBlock.
		next := page at: 'next' ].
	^ self
]
