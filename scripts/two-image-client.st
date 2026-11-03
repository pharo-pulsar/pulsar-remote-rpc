| directory port dispatcher client calls blob |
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
	Transcript show: 'Two-image RPC smoke passed'; cr.
] ensure: [
	client close.
	(directory / 'stop.txt') writeStreamDo: [ :stream | stream nextPutAll: 'stop' ] ].
