| server directory |
directory := FileLocator workingDirectory.
server := PRCServer new.
server dispatcher
	register: 'Bench.echo' do: [ :value | value ];
	register: 'Bench.slow' do: [ :ignored |
		(Delay forMilliseconds: 500) wait.
		'ok' ].
server startOnPort: 0.
(directory / 'ready.txt') writeStreamDo: [ :stream | stream nextPutAll: server port asString ].
[ (directory / 'stop.txt') exists ] whileFalse: [ (Delay forMilliseconds: 50) wait ].
server stop.
