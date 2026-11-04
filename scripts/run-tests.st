| classes count |
classes := { PRCCodecTest. PRCFrameTest. PRCObjectRegistryTest. PRCReferenceTrackerTest. PRCConnectionTest. PRCObjectProxyTest }.
count := 0.
classes do: [ :testClass |
	| result |
	result := testClass suite run.
	count := count + result runCount.
	(result failures isEmpty and: [ result errors isEmpty ]) ifFalse: [
		Transcript show: testClass name; show: ': '; show: result printString; cr.
		result failures do: [ :failure | Transcript show: failure printString; cr ].
		result errors do: [ :error | Transcript show: error printString; cr ].
		Error signal: 'RPC tests failed' ] ].
Transcript show: count printString; show: ' RPC tests passed'; cr.
