| port remote globals collectionClass collection fixture seen block local large paging source |
port := (FileLocator workingDirectory / 'ready.txt') readStreamDo: [ :stream | stream upToEnd asInteger ].
remote := PRCConnection connectTo: '127.0.0.1' port: port dispatcher: PRCDispatcher new.
[
    (remote call: 'crashExportedCount' with: nil timeoutMilliseconds: 3000) = 0
        ifFalse: [ Error signal: 'Exports survived client VM exit' ].
    globals := remote environment.
    collectionClass := globals at: #OrderedCollection.
    collection := collectionClass new.
    collection add: 42.
    collection size = 1 ifFalse: [ Error signal: 'Ordinary collection send failed' ].
    collection class == collectionClass ifFalse: [ Error signal: 'Remote class identity changed' ].
    (globals at: #OrderedCollection) == collectionClass ifFalse: [ Error signal: 'Proxy is not canonical' ].
    source := (collectionClass >> #add:) sourceCode.
    (source includesSubstring: 'add:') ifFalse: [ Error signal: 'Compiled method/source navigation failed' ].
    seen := OrderedCollection new.
    collection do: [ :each | seen add: each ].
    seen = #(42) asOrderedCollection ifFalse: [ Error signal: 'Ordinary block callback failed' ].
    fixture := (globals at: #PRCObjectFixture) new.
    (fixture evaluate: [ :target | target initializationCount + 41 ]) = 42
        ifFalse: [ Error signal: 'Reentrant block callback failed' ].
    (fixture echo: #élève:) == #élève: ifFalse: [ Error signal: 'Symbol lost its type' ].
    (fixture echo: $é) == $é ifFalse: [ Error signal: 'Character lost its type' ].
    local := OrderedCollection with: Object new.
    (fixture echo: local) == local ifFalse: [ Error signal: 'Argument did not return to its owner' ].
    block := fixture adder.
    (block value: 41) = 42 ifFalse: [ Error signal: 'Target block proxy failed' ].
    large := (globals at: #Array) new: 5000.
    (PRCRemoteObject isProxy: large) ifFalse: [ Error signal: 'Array did not travel by reference' ].
    large size = 5000 ifFalse: [ Error signal: 'Large remote array size changed' ].
    paging := remote collectionFor: large.
    paging remoteObject == large ifFalse: [ Error signal: 'Paging created a second object identity' ].
    (paging pageFrom: 1 count: 128) at: 'items'.
    globals := nil. collectionClass := nil. collection := nil. fixture := nil.
    block := nil. large := nil. paging := nil.
    Smalltalk garbageCollect.
    remote flushCollectedReferences.
    remote call: 'collectReferences' with: nil timeoutMilliseconds: 3000.
    Smalltalk garbageCollect.
    remote flushCollectedReferences.
    (remote call: 'exportedCount' with: nil timeoutMilliseconds: 3000) = 0
        ifFalse: [ Error signal: 'Unused target references were retained' ].
    remote exportedCount = 0 ifFalse: [ Error signal: 'Unused callback/argument references were retained' ].
    Transcript show: 'Two-image object model, callback, GC and abrupt-exit cleanup passed'; cr
] ensure: [ remote close ].
