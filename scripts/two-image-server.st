| server directory |
directory := FileLocator workingDirectory.
server := PRCServer new.
server dispatcher
	register: 'echo' do: [ :value | value ];
	register: 'nested' do: [ :value |
		server sessions first call: 'double' with: value timeoutMilliseconds: 3000 ];
	register: 'fail' do: [ :ignored | Error signal: 'intentional failure' ].
server startOnPort: 0.
(directory / 'ready.txt') writeStreamDo: [ :stream | stream nextPutAll: server port asString ].
[ (directory / 'stop.txt') exists ] whileFalse: [ (Delay forMilliseconds: 50) wait ].
server stop.
