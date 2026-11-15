Extension { #name : 'OpalCompiler' }

{ #category : '*PulsarRemoteRPC-Core' }
OpalCompiler >> evaluateWithErrorsDo: anErrorBlock [
	"Evaluate the configured source with the configured receiver without the deprecated
	 failBlock: API. Compilation errors are passed to anErrorBlock (a notice) and answer
	 nil; runtime errors keep propagating. Uses doCompile plus the notice list, which is
	 the portable compilation contract across Opal builds."
	| compilationResult |
	compilationResult := self doCompile.
	compilationResult isError ifTrue: [
		( compilationResult ast allNotices select: [ :each | each isErrorOn: self ] ) sorted do: [ :notice |
			^ anErrorBlock cull: notice ].
		^ nil ].
	^ self receiver withArgs: #() executeMethod: compilationResult compiledMethod
]
