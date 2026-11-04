| directory port remote iterations bytes start elapsed calls slow interactive
  diagnostics |
directory := FileLocator workingDirectory.
port := (directory / 'ready.txt') contents asInteger.
remote := PRCConnection connectTo: '127.0.0.1' port: port
	dispatcher: PRCDispatcher new.
[
	bytes := ByteArray new: 1024 withAll: 42.
	iterations := 500.
	10 timesRepeat: [ remote call: 'Bench.echo' with: bytes timeoutMilliseconds: 3000 ].
	start := Time millisecondClockValue.
	iterations timesRepeat: [
		(remote call: 'Bench.echo' with: bytes timeoutMilliseconds: 3000) = bytes
			ifFalse: [ self error: 'Sequential echo mismatch' ] ].
	elapsed := (Time milliseconds: Time millisecondClockValue since: start) max: 1.
	Transcript show: 'Sequential 1 KiB echoes: '; show: iterations printString;
		show: ' in '; show: elapsed printString; show: ' ms ('.
	Transcript show: (iterations * 1000 / elapsed) asFloat printString;
		show: ' calls/s)'; cr.

	start := Time millisecondClockValue.
	20 timesRepeat: [
		calls := (1 to: 32) collect: [ :index |
			remote request: 'Bench.echo' with: index ].
		calls withIndexDo: [ :call :index |
			(call waitForMilliseconds: 3000) = index
				ifFalse: [ self error: 'Concurrent echo mismatch' ] ] ].
	elapsed := (Time milliseconds: Time millisecondClockValue since: start) max: 1.
	Transcript show: '32 at a time: 640 calls in '; show: elapsed printString;
		show: ' ms ('; show: (640000 / elapsed) asFloat printString;
		show: ' calls/s)'; cr.

	slow := remote request: 'Bench.slow' with: nil lane: 'bulk'.
	(Delay forMilliseconds: 50) wait.
	start := Time millisecondClockValue.
	interactive := remote call: 'Bench.echo' with: 7 timeoutMilliseconds: 3000.
	elapsed := Time milliseconds: Time millisecondClockValue since: start.
	interactive = 7 ifFalse: [ self error: 'Interactive echo mismatch' ].
	(slow waitForMilliseconds: 3000) = 'ok' ifFalse: [ self error: 'Bulk call mismatch' ].
	Transcript show: 'Interactive latency during 500 ms bulk call: ';
		show: elapsed printString; show: ' ms'; cr.

	diagnostics := remote call: 'RPC.diagnostics' with: nil timeoutMilliseconds: 3000.
	Transcript show: 'Server diagnostics: '; show: diagnostics printString; cr.
] ensure: [
	remote close.
	(directory / 'stop.txt') writeStreamDo: [ :stream | stream nextPutAll: 'done' ] ].
