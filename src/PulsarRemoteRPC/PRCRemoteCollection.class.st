"A local bounded paging view over the canonical remote object; it is not a second proxy identity."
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
^ connection release: object timeoutMilliseconds: 3000
]

{ #category : #'private' }
PRCRemoteCollection >> pageSize: anInteger [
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
| page |
page := self pageFrom: anIndex count: 1.
(page at: 'items') isEmpty ifTrue: [ self error: 'Index out of bounds' ].
^ (page at: 'items') first
]

{ #category : #'private' }
PRCRemoteCollection >> pageFrom: start count: count [
| response |
connection validateRemoteReference: self reference.
response := connection call: 'Collection.page' with: (Dictionary newFrom: {
    'receiver' -> self reference. 'start' -> start. 'count' -> count }) timeoutMilliseconds: 3000.
response at: 'items' put: ((response at: 'items') collect: [ :item | connection objectFor: item ]).
^ response
]

{ #category : #'private' }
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
