| directory port dispatcher client calls blob localObject localReference remoteReference |
directory := FileLocator workingDirectory.
port := (directory / 'ready.txt') readStreamDo: [ :stream | stream upToEnd asInteger ].
dispatcher := PRCDispatcher new.
dispatcher register: 'double' do: [ :number | number * 2 ].
client := PRCConnection connectTo: '127.0.0.1' port: port dispatcher: dispatcher.
[
	blob := ByteArray new: 200000 withAll: 42.
	(client call: 'echo' with: blob timeoutMilliseconds: 3000) = blob
		ifFalse: [ Error signal: 'Large ByteArray round trip failed' ].
	calls := (1 to: 32) collect: [ :index | client request: 'echo' with: { index. 'été' } ].
	calls withIndexDo: [ :call :index |
		(call waitForMilliseconds: 3000) = { index. 'été' }
			ifFalse: [ Error signal: 'Concurrent request failed' ] ].
	(client call: 'nested' with: 21 timeoutMilliseconds: 3000) = 42
		ifFalse: [ Error signal: 'Nested callback failed' ].
	localObject := OrderedCollection with: 'local'.
	localReference := client export: localObject.
	(client call: 'echo' with: localReference timeoutMilliseconds: 3000) == localObject
		ifFalse: [ Error signal: 'Reference did not return to its owner' ].
	remoteReference := client call: 'exportObject' with: nil timeoutMilliseconds: 3000.
	(remoteReference isKindOf: PRCReference)
		ifFalse: [ Error signal: 'Remote object did not arrive as a reference' ].
	(client call: 'isOriginal' with: remoteReference timeoutMilliseconds: 3000)
		ifFalse: [ Error signal: 'Owner did not resolve its own reference' ].
	Transcript show: 'Two-image RPC smoke passed'; cr.
] ensure: [
	client close.
	(directory / 'stop.txt') writeStreamDo: [ :stream | stream nextPutAll: 'stop' ] ].
