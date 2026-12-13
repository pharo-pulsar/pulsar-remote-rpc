"
Two-ended loopback tests of canonical proxies, ordinary method forwarding, copy policy, returning an object to its owner, reentrant block callbacks, paging, and GC-driven reference release.
"
Class {
	#name : 'PRCObjectProxyTest',
	#superclass : 'TestCase',
	#instVars : [
		'server',
		'client',
		'clientDispatcher'
	],
	#category : 'PulsarRemoteRPC-Tests',
	#package : 'PulsarRemoteRPC-Tests'
}

{ #category : 'private' }
PRCObjectProxyTest >> collectAndFlush [
Smalltalk garbageCollect.
client flushCollectedReferences.
server sessions do: [ :session | session flushCollectedReferences ]
]

{ #category : 'private' }
PRCObjectProxyTest >> fixture [
^ (client environment at: #PRCObjectFixture) new
]

{ #category : 'private' }
PRCObjectProxyTest >> nestedContainers: count [
| inner |
inner := Set with: 1.
count - 1 timesRepeat: [ inner := Array with: inner ].
^ inner
]

{ #category : 'running' }
PRCObjectProxyTest >> setUp [
	super setUp.
	server := PRCServer new.
	server startOnPort: 0.
	clientDispatcher := PRCDispatcher new.
	client := PRCConnection connectTo: '127.0.0.1' port: server port dispatcher: clientDispatcher.
	client autoDebugFailures: false
]

{ #category : 'private' }
PRCObjectProxyTest >> tearDown [
client ifNotNil: [ client close ]. server ifNotNil: [ server stop ]. super tearDown
]

{ #category : 'tests' }
PRCObjectProxyTest >> testApplicationContainersTravelByReference [
| fixture array dictionary |
fixture := self fixture.
array := { Object new. Object new }.
dictionary := Dictionary newFrom: { #answer -> array }.
self assert: (fixture echo: array) identicalTo: array.
self assert: (fixture firstOf: array) identicalTo: array first.
self assert: (fixture echo: dictionary) identicalTo: dictionary.
self assert: client exportedCount equals: 3
]

{ #category : 'tests' }
PRCObjectProxyTest >> testBlockProxiesEvaluateOnTheirOwnerImage [
	| block before exports |
	block := self fixture detachedBlock.
	self assert: ( PRCRemoteObject localClassOf: block ) equals: PRCRemoteBlockClosure.
	self assert: block isBlock.
	self assert: block numArgs equals: 1.
	before := client exportedCount.
	"The ^ inside answered from its unwound home frame: the service converts BlockCannotReturn and delivers 99 as the call result instead of faulting this image."
	self assert: ( block value: 1 ) equals: 99.
	self assert: ( block value: 0 ) equals: 7.
	self assert: ( block cull: 5 ) equals: 99.
	self assert: ( block valueWithArguments: ( Array with: 2 ) ) equals: 99.
	exports := client exportedCount.
	self assert: exports equals: before
]

{ #category : 'tests' }
PRCObjectProxyTest >> testCallbackCanReenterTarget [
| fixture seen |
fixture := self fixture.
seen := nil.
self assert: (fixture evaluate: [ :target |
    seen := target. target initializationCount + 41 ]) equals: 42.
self assert: seen identicalTo: fixture
]

{ #category : 'tests' }
PRCObjectProxyTest >> testCallbackExportIsReleasedAfterUse [
| fixture owner |
fixture := self fixture.
self assert: (fixture evaluate: [ :target | target initializationCount ]) equals: 1.
owner := server sessions first.
Smalltalk garbageCollect.
owner flushCollectedReferences.
self assert: client exportedCount equals: 0
]

{ #category : 'tests' }
PRCObjectProxyTest >> testCanonicalIdentityAndTargetEquality [
| globals first second set |
globals := client environment.
first := (globals at: #OrderedCollection) new.
second := (globals at: #OrderedCollection) new.
self deny: first == second.
self assert: first = second.
self assert: first hash equals: second hash.
self assert: first yourself identicalTo: first.
set := IdentitySet with: first.
self assert: (set includes: first yourself)
]

{ #category : 'tests' }
PRCObjectProxyTest >> testClosedProxyPrintStringDoesNotForward [
	| proxy text |

	proxy := self fixture.
	client close.
	text := proxy printString.
	self assert: (text includesSubstring: 'PRCObjectFixture').
	self assert: (text includesSubstring: 'unavailable').
	self assert: proxy printString equals: text
]

{ #category : 'tests' }
PRCObjectProxyTest >> testCollectedReferencesAreDroppedInBatches [
| references owner batches objects weak |
batches := 0.
objects := (1 to: 1200) collect: [ :ignored | Object new ].
server dispatcher register: 'many' withSessionDo: [ :ignored :session |
    objects collect: [ :object | session export: object ] ].
server dispatcher register: 'barrier' do: [ :ignored | nil ].
server dispatcher register: 'Object.drop' withSessionDo: [ :entries :session |
    batches := batches + 1. PRCObjectService drop: entries in: session ].
references := client call: 'many' with: nil timeoutMilliseconds: 3000.
owner := server sessions first.
self assert: owner exportedCount equals: 1200.
weak := WeakArray with: references.
references := nil.
"Let the reader retire the completed large response before testing collection."
client call: 'barrier' with: nil timeoutMilliseconds: 3000.
Smalltalk garbageCollect.
self assert: weak first isNil.
client flushCollectedReferences.
self assert: owner exportedCount equals: 0.
self assert: batches equals: 2
]

{ #category : 'tests' }
PRCObjectProxyTest >> testConcurrentCanonicalProxyCreation [
| reference proxies done |
reference := client referenceFor: client environment.
proxies := Array new: 16.
done := Semaphore new.
1 to: proxies size do: [ :index |
    [ proxies at: index put: (client proxyFor: reference). done signal ] fork ].
proxies size timesRepeat: [ self deny: (done waitTimeoutMilliseconds: 3000) ].
proxies do: [ :proxy | self assert: proxy identicalTo: proxies first ]
]

{ #category : 'tests' }
PRCObjectProxyTest >> testCopyPolicyCoversBudgetsAndExactClasses [
self assert: (PRCObjectService isCopyValue: (Set with: 1 with: 'a')).
self assert: (PRCObjectService isCopyValue: (Dictionary newFrom: { 3 -> 'x' })).
self assert: (PRCObjectService isCopyValue: ((1 to: PRCObjectService maxCopyItems) asArray)).
self deny: (PRCObjectService isCopyValue: ((1 to: PRCObjectService maxCopyItems + 1) asArray)).
self deny: (PRCObjectService isCopyValue: (Set with: Object new)).
self deny: (PRCObjectService isCopyValue: (IdentitySet with: 1)).
self assert: (PRCObjectService isCopyValue: (self nestedContainers: PRCObjectService maxCopyDepth)).
self deny: (PRCObjectService isCopyValue: (self nestedContainers: PRCObjectService maxCopyDepth + 1))
]

{ #category : 'tests' }
PRCObjectProxyTest >> testDefaultRetentionSurvivesLongImagePause [
| now owner fixture |
now := 1000.
fixture := self fixture.
owner := server sessions first.
owner leaseClock: [ now ].
now := 10000000.
self assert: owner sweepExpiredExports equals: 0.
self assert: fixture initializationCount equals: 1
]

{ #category : 'tests' }
PRCObjectProxyTest >> testEveryInheritedSelectorHasAPolicy [
ProtoObject selectors do: [ :selector |
    self assert: ((PRCRemoteObject includesSelector: selector)
        or: [ PRCRemoteObject localInheritedSelectors includes: selector ]) ]
]

{ #category : 'tests' }
PRCObjectProxyTest >> testEveryProxySelectorHasAPolicy [
	"Instance-side selectors are proxy protocol unless they are proxy infrastructure: infrastructure never shadows a message the proxied object could implement."
	PRCRemoteObject withAllSubclasses do: [ :each |
		each selectors do: [ :selector |
			self assert: ( ( selector asString beginsWith: 'prc' )
				or: [ each proxyProtocolSelectors includes: selector ] ) ] ]
]

{ #category : 'tests' }
PRCObjectProxyTest >> testExplicitCallbackCancellationBreaksCycle [
| fixture callback |
fixture := self fixture.
callback := [ :ignored | fixture initializationCount ].
fixture stored: callback.
self assert: client exportedCount equals: 1.
fixture stored: nil.
callback := nil.
fixture := nil.
self collectAndFlush.
self collectAndFlush.
self assert: client exportedCount equals: 0.
self assert: server sessions first exportedCount equals: 0
]

{ #category : 'tests' }
PRCObjectProxyTest >> testExportedContainerKeepsItsReference [
| fixture array |
fixture := self fixture.
array := { 1 . 2 . 3 }.
client export: array.
self assert: client exportedCount equals: 1.
self assert: (fixture echo: array) identicalTo: array.
self assert: client exportedCount equals: 1
]

{ #category : 'tests' }
PRCObjectProxyTest >> testExportsAfterAnInvalidOwnerReferenceAreReleased [
| now reference pending owner |
now := 1000.
owner := server sessions first.
client leaseClock: [ now ].
client leaseMilliseconds: 100.
reference := client export: Object new.
server dispatcher register: 'mixedResponse' do: [ :value |
    (Delay forMilliseconds: 100) wait.
    { value. PRCValueTransfer on: Object new } ].
pending := client request: 'mixedResponse' with: reference.
now := 1100.
self should: [ pending waitForMilliseconds: 3000 ] raise: Error.
server dispatcher register: 'barrier' do: [ :ignored | nil ].
client call: 'barrier' with: nil timeoutMilliseconds: 3000.
self collectAndFlush.
self assert: owner exportedCount equals: 0
]

{ #category : 'tests' }
PRCObjectProxyTest >> testFailedMessageEncodingRollsBackAutomaticExports [
	"The request publishes live arguments and five max-size ByteArray values;
	the 1MB frame limit then makes encoding fail with every codec, and the
	publications must still roll back."

	| fixture arguments |
	fixture := self fixture.
	arguments := ( ( 1 to: 50 ) collect: [ :each | Object new ] )
		, ( ( 1 to: 5 ) collect: [ :each | ByteArray new: 262144 ] ).
	self should: [ client invoke: fixture selector: #echo: arguments: arguments ] raise: Error.
	self assert: client exportedCount equals: 0.
	self assert: fixture initializationCount equals: 1
]

{ #category : 'tests' }
PRCObjectProxyTest >> testLargeResultsRemainReferences [
| fixture payload remotePayload |
fixture := self fixture.
payload := ByteArray new: 300000 withAll: 42.
fixture stored: payload.
self assert: fixture stored identicalTo: payload.
remotePayload := (client environment at: #ByteArray) new: 300000.
self assert: (PRCRemoteObject isProxy: remotePayload).
self assert: remotePayload size equals: 300000
]

{ #category : 'tests' }
PRCObjectProxyTest >> testLastAliasControlsAutomaticDrop [
| first second owner |
first := self fixture.
second := first.
owner := server sessions first.
first := nil.
self collectAndFlush.
self assert: owner exportedCount equals: 1.
self assert: second initializationCount equals: 1.
second := nil.
self collectAndFlush.
self assert: owner exportedCount equals: 0
]

{ #category : 'tests' }
PRCObjectProxyTest >> testLateResponseExportsAreReleased [
| owner |
owner := server sessions first.
server dispatcher register: 'lateObject' withSessionDo: [ :ignored :session |
    (Delay forMilliseconds: 100) wait.
    PRCObjectService resultFor: Object new in: session ].
self should: [ client call: 'lateObject' with: nil timeoutMilliseconds: 10 ] raise: Error.
(Delay forMilliseconds: 200) wait.
self collectAndFlush.
self assert: owner exportedCount equals: 0
]

{ #category : 'tests' }
PRCObjectProxyTest >> testLiteralContainerArgumentTravelsByValue [
| fixture |
fixture := self fixture.
fixture stored: 'needle'.
self assert: (fixture firstMatchIn: (Set with: 'hay' with: 'needle')) equals: 'needle'.
self assert: (fixture firstMatchIn: (OrderedCollection with: 1 with: 2)) isNil.
self assert: client exportedCount equals: 0.
self assert: (PRCRemoteObject isProxy: (fixture echo: (Set with: 1)))
]

{ #category : 'tests' }
PRCObjectProxyTest >> testManagementNamesAreTargetMessages [
| proxy |
proxy := self fixture.
self assert: proxy connection identicalTo: #targetConnection.
self assert: proxy reference identicalTo: #targetReference.
self assert: proxy metadata identicalTo: #targetMetadata.
self assert: proxy release identicalTo: #targetRelease.
self assert: (proxy send: #ignored withArguments: #() timeoutMilliseconds: 1) identicalTo: #targetSend.
self assert: proxy initializationCount equals: 1.
self assert: proxy initialize identicalTo: proxy.
self assert: proxy initializationCount equals: 2.
self assert: (client release: proxy timeoutMilliseconds: 3000).
self should: [ proxy metadata ] raise: Error
]

{ #category : 'tests' }
PRCObjectProxyTest >> testOrdinaryWorkflowWithoutCatalogs [
| globals collectionClass collection |
globals := client environment.
collectionClass := globals at: #OrderedCollection.
collection := collectionClass new.
self assert: (collection add: 42) equals: 42.
self assert: collection size equals: 1.
self assert: collection first equals: 42.
self assert: collection class identicalTo: collectionClass.
self assert: (globals at: #OrderedCollection) identicalTo: collectionClass.
self assert: collection yourself identicalTo: collection.
self assert: collectionClass name identicalTo: #OrderedCollection.
self assert: ((collectionClass >> #add:) sourceCode includesSubstring: 'add:')
]

{ #category : 'Protocol (tests) - 27 selector(s)' }
PRCObjectProxyTest >> testPagingViewKeepsCanonicalProxyAlive [
	| original pager weak |
	original := ( client environment at: #Array ) with: 42.
	pager := client collectionFor: original.
	self assert: pager identicalTo: original.
	self assert: ( PRCRemoteObject localClassOf: pager ) equals: PRCRemoteCollection.
	weak := WeakArray with: original.
	original := nil.
	pager := nil.
	Smalltalk garbageCollect.
	self assert: weak first isNil
]

{ #category : 'tests' }
PRCObjectProxyTest >> testProtoObjectsCanBeProxiedAndReturnedToTheirOwner [
| proxy local |
proxy := (client environment at: #ProtoObject) new.
self assert: proxy class name identicalTo: #ProtoObject.
local := ProtoObject new.
self assert: (self fixture echo: local) identicalTo: local
]

{ #category : 'tests' }
PRCObjectProxyTest >> testProxyCacheIsWeak [
| reference proxy weak |
reference := client referenceFor: client environment.
proxy := client proxyFor: reference.
weak := WeakArray with: proxy.
proxy := nil.
Smalltalk garbageCollect.
self assert: weak first isNil.
self assert: client sweepProxyCache equals: 1.
self assert: (PRCRemoteObject isProxy: (client proxyFor: reference))
]

{ #category : 'tests' }
PRCObjectProxyTest >> testRestartInvalidatesOldProxies [
| old |
old := client environment.
server stop.
server := PRCServer new.
server startOnPort: 0.
client close.
client := PRCConnection connectTo: '127.0.0.1' port: server port dispatcher: clientDispatcher.
self should: [ old at: #Object ] raise: Error.
self should: [ client proxyFor: old ] raise: PRCReferenceError.
self assert: (client environment at: #Object) name identicalTo: #Object
]

{ #category : 'tests' }
PRCObjectProxyTest >> testReturnedBlockExecutesOnTarget [
| block |
block := self fixture adder.
self assert: (PRCRemoteObject isProxy: block).
self assert: (block value: 41) equals: 42
]

{ #category : 'tests' }
PRCObjectProxyTest >> testRunningCallKeepsResolvedReceiverAliveAfterDrop [
| fixture call gate entered owner |
fixture := self fixture.
gate := Semaphore new.
entered := Semaphore new.
owner := server sessions first.
server dispatcher register: 'holdObject' do: [ :object |
    entered signal.
    gate wait.
    object initializationCount ].
call := client request: 'holdObject' with: (client referenceFor: fixture).
self deny: (entered waitTimeoutMilliseconds: 3000).
fixture := nil.
[ self collectAndFlush.
  self assert: owner exportedCount equals: 0 ] ensure: [ gate signal ].
self assert: (call waitForMilliseconds: 3000) equals: 1
]

{ #category : 'tests' }
PRCObjectProxyTest >> testStaleDropDoesNotInvalidateNewPublication [
| fixture reference acknowledged |
fixture := self fixture.
reference := client referenceFor: fixture.
self assert: fixture yourself identicalTo: fixture.
acknowledged := client call: 'Object.drop'
    with: { { reference identifier. reference generation } } timeoutMilliseconds: 3000.
self assert: acknowledged isEmpty.
self assert: fixture initializationCount equals: 1
]

{ #category : 'tests' }
PRCObjectProxyTest >> testStylingProxyBehaviorParsesLocallyWithoutWireCalls [
	| facade stub visitor tags before |
	facade := client environment at: #PRCObjectFixture.
	facade selectors.
	stub := PRCStylerRequestorStub new.
	stub behavior: facade.
	visitor := GtkTextStyleVisitor new.
	visitor requestor: stub.
	before := server sessions first exportedCount.
	tags := visitor styleMethod: ( 'printer: anObject' , String cr , String tab , '^ anObject size' ).
	self deny: tags isEmpty.
	self assert: server sessions first exportedCount equals: before
]

{ #category : 'tests' }
PRCObjectProxyTest >> testValueTypesAndOwnerIdentity [
| fixture large |
fixture := self fixture.
self assert: (fixture echo: #élève:) identicalTo: #élève:.
self assert: (fixture echo: $é) identicalTo: $é.
large := 1 bitShift: 100.
self assert: (fixture echo: large) identicalTo: large.
self assert: (fixture firstOf: { large }) identicalTo: large
]
