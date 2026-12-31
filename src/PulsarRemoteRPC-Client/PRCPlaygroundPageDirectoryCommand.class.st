"
Resolves the Playground page cache directory inside the target image. Honors a configured NewTools Playground cache when present and otherwise uses the standard target-local play-cache directory, without requiring Spec or NewTools on minimal targets.
"
Class {
	#name : 'PRCPlaygroundPageDirectoryCommand',
	#superclass : 'PRCRemoteCommand',
	#category : 'PulsarRemoteRPC-Client',
	#package : 'PulsarRemoteRPC-Client'
}

{ #category : 'execution' }
PRCPlaygroundPageDirectoryCommand >> execute [
	| presenterClass |
	presenterClass := Smalltalk at: #StPlaygroundPresenter ifAbsent: [ nil ].
	(presenterClass notNil
		and: [ presenterClass respondsTo: #cacheDirectory ])
		ifTrue: [ ^ presenterClass cacheDirectory ensureCreateDirectory ].
	^ (FileLocator localDirectory / 'play-cache') ensureCreateDirectory
]

{ #category : 'execution' }
PRCPlaygroundPageDirectoryCommand >> executionLane [
	^ 'bulk'
]
