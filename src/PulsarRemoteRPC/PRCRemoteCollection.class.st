"Local paging view over the canonical proxy for a target SequenceableCollection. It retains that proxy; it is not a second identity. Use this for bounded iteration when a large result should not be transferred or exported element by element.

Target image:
    PRCServer new startOnPort: 9000.

Client image:
    remote := PRCConnection connectTo: '127.0.0.1' port: 9000 dispatcher: PRCDispatcher new.
    remoteArray := (remote environment at: #Array) new: 1000.
    pageView := remote collectionFor: (remote referenceFor: remoteArray).
    pageView pageFrom: 1 count: 128.
    pageView at: 250.

Indexing is one-based, pages contain at most 128 items, and a page reflects the current collection rather than a frozen snapshot. Explicit release invalidates all aliases of the underlying proxy; normally let the view and proxy be collected instead."
Class {
	#name : #PRCRemoteCollection,
	#superclass : #Object,
	#instVars : [ 'connection', 'object', 'pageSize' ],
	#category : #'PulsarRemoteRPC-References',
	#package : #PulsarRemoteRPC
}

{ #category : #'private' }
PRCRemoteCollection class >> on: aConnection object: aProxy [
^ self new initializeOn: aConnection object: aProxy
]

{ #category : #'private' }
PRCRemoteCollection >> initializeOn: aConnection object: aProxy [
connection := aConnection. object := aProxy. pageSize := 128. ^ self
]

{ #category : #'private' }
PRCRemoteCollection >> remoteObject [
	"Answer the canonical underlying proxy. Other references to the same target object have this identity, even if this paging view is discarded."
^ object
]

{ #category : #'private' }
PRCRemoteCollection >> reference [
^ connection referenceFor: object
]

{ #category : #'private' }
PRCRemoteCollection >> connection [
^ connection
]

{ #category : #'private' }
PRCRemoteCollection >> metadata [
^ self reference metadata
]

{ #category : #'private' }
PRCRemoteCollection >> send: selector withArguments: arguments timeoutMilliseconds: milliseconds [
^ connection invoke: object selector: selector arguments: arguments timeoutMilliseconds: milliseconds
]

{ #category : #'private' }
PRCRemoteCollection >> release [
	"Explicitly revoke the underlying remote ID for every alias in this session. Only use when ownership calls for revocation; dropping the view normally allows automatic GC cleanup."
^ connection release: object timeoutMilliseconds: 3000
]

{ #category : #'private' }
PRCRemoteCollection >> pageSize: anInteger [
	"Set the maximum number of items requested by do: per page (1 through 128). Individual pages may be shorter to meet the byte budget."
(anInteger isInteger and: [ anInteger between: 1 and: 128 ])
    ifFalse: [ self error: 'Invalid remote collection page size' ].
pageSize := anInteger
]

{ #category : #'private' }
PRCRemoteCollection >> size [
^ object size
]

{ #category : #'private' }
PRCRemoteCollection >> at: anIndex [
	"Fetch exactly one one-based item from the current target collection. A non-scalar item becomes a canonical proxy; this is a remote round trip."
| page |
page := self pageFrom: anIndex count: 1.
(page at: 'items') isEmpty ifTrue: [ self error: 'Index out of bounds' ].
^ (page at: 'items') first
]

{ #category : #'private' }
PRCRemoteCollection >> pageFrom: start count: count [
	"Fetch one bounded page beginning at the one-based start index. Answer a
        map with items, start, next, size and done. Convert reference items to
        canonical proxies; continue at the returned next index because the
        server may stop early to meet its byte limit."
| response |
connection validateRemoteReference: self reference.
response := connection call: 'Collection.page' with: (Dictionary newFrom: {
    'receiver' -> self reference. 'start' -> start. 'count' -> count }) timeoutMilliseconds: 3000.
response at: 'items' put: ((response at: 'items') collect: [ :item | connection objectFor: item ]).
^ response
]

{ #category : #'private' }
PRCRemoteCollection >> do: aBlock [
	"Fix the initial size for this traversal and advance by the server-returned next index. A concurrent target mutation can still change membership or invalidate an index."
| next last page |
next := 1.
last := self size.
[ next <= last ] whileTrue: [
    page := self pageFrom: next count: (pageSize min: last - next + 1).
    (page at: 'items') do: aBlock.
    next := page at: 'next' ].
^ self
]
