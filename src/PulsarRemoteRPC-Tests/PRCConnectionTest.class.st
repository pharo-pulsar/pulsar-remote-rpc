Class {
	#name : #PRCConnectionTest,
	#superclass : #TestCase,
	#instVars : [ 'server', 'client', 'clientDispatcher' ],
	#category : #'PulsarRemoteRPC-Tests',
	#package : #'PulsarRemoteRPC-Tests'
}

{ #category : #running }
PRCConnectionTest >> setUp [
	super setUp.
	server := PRCServer new.
	server dispatcher register: 'echo' do: [ :value | value ].
	server startOnPort: 0.
	clientDispatcher := PRCDispatcher new.
	client := PRCConnection connectTo: '127.0.0.1' port: server port dispatcher: clientDispatcher
]

{ #category : #running }
PRCConnectionTest >> tearDown [
	client ifNotNil: [ client close ].
	server ifNotNil: [ server stop ].
	super tearDown
]

{ #category : #tests }
PRCConnectionTest >> testEchoAndConcurrentRequests [
	| calls blob |
	blob := ByteArray new: 200000 withAll: 42.
	self assert: (client call: 'echo' with: blob timeoutMilliseconds: 3000) equals: blob.
	calls := (1 to: 32) collect: [ :index | client request: 'echo' with: { index. 'été' } ].
	calls withIndexDo: [ :call :index |
		self assert: (call waitForMilliseconds: 3000) equals: { index. 'été' } ].
	self assert: client pendingCount equals: 0
]

{ #category : #tests }
PRCConnectionTest >> testNestedBidirectionalCall [
	clientDispatcher register: 'double' do: [ :number | number * 2 ].
	server dispatcher register: 'callback' do: [ :number |
		server sessions first call: 'double' with: number timeoutMilliseconds: 3000 ].
	self assert: (client call: 'callback' with: 21 timeoutMilliseconds: 3000) equals: 42
]

{ #category : #tests }
PRCConnectionTest >> testNotificationsAndRemoteError [
	| received notice |
	received := Semaphore new.
	clientDispatcher register: 'notice' do: [ :value | notice := value. received signal ].
	server dispatcher register: 'sendNotice' do: [ :ignored |
		server sessions first notify: 'notice' with: 'hello'.
		true ].
	client call: 'sendNotice' with: nil timeoutMilliseconds: 3000.
	self deny: (received waitTimeoutMilliseconds: 3000).
	self assert: notice equals: 'hello'.
	server dispatcher register: 'fail' do: [ :ignored | self error: 'intentional' ].
	self should: [ client call: 'fail' with: nil timeoutMilliseconds: 3000 ] raise: Error
]

{ #category : #tests }
PRCConnectionTest >> testTimeoutAndDisconnectFailPendingCalls [
	| call |
	server dispatcher register: 'slow' do: [ :ignored | (Delay forMilliseconds: 250) wait. true ].
	self should: [ client call: 'slow' with: nil timeoutMilliseconds: 10 ] raise: Error.
	self assert: client pendingCount equals: 0.
	call := client request: 'slow' with: nil.
	client close.
	self should: [ call waitForMilliseconds: 1000 ] raise: Error.
	self assert: client pendingCount equals: 0
]

{ #category : #tests }
PRCConnectionTest >> testEncodingErrorsDoNotBreakConnection [
	server dispatcher register: 'unsupported' do: [ :ignored | Object new ].
	server dispatcher register: 'oversized' do: [ :ignored | ByteArray new: 1048576 withAll: 42 ].
	self should: [ client call: 'unsupported' with: nil timeoutMilliseconds: 3000 ] raise: Error.
	self should: [ client call: 'oversized' with: nil timeoutMilliseconds: 3000 ] raise: Error.
	self should: [ client request: 'echo' with: Object new ] raise: Error.
	self assert: (client call: 'echo' with: 123 timeoutMilliseconds: 3000) equals: 123
]

{ #category : #tests }
PRCConnectionTest >> testClosedSessionIsRemovedFromServer [
	self assert: (client call: 'echo' with: 1 timeoutMilliseconds: 3000) equals: 1.
	self assert: server sessions size equals: 1.
	client close.
	1 to: 20 do: [ :ignored |
		server sessions isEmpty ifTrue: [ ^ self ].
		(Delay forMilliseconds: 50) wait ].
	self assert: server sessions isEmpty
]
