"
Ends itself while fetching frames and returns a stale result. Exercises a fetch completing concurrently with session teardown.
"
Class {
	#name : 'PRCRemoteSessionEndFetchFixture',
	#superclass : 'PRCRemoteDebugSession',
	#category : 'PulsarRemoteRPC-Tests',
	#package : 'PulsarRemoteRPC-Tests'
}

{ #category : 'testing' }
PRCRemoteSessionEndFetchFixture >> fetchFrames [

	self markEnded.
	^ { Object new }
]
