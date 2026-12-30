Extension { #name : 'PRCConnection' }

{ #category : '*PulsarRemoteRPC-Client' }
PRCConnection >> ensureCommandInstalled: aClass [
	| candidate bytes |

	self isRunning ifFalse: [ PRCConnectionClosed signal: 'RPC connection closed' ].
	commandInstallationLock ifNil: [
		stateLock critical: [
			commandInstallationLock ifNil: [ commandInstallationLock := Mutex new ] ] ].
	^ commandInstallationLock critical: [
		self isRunning ifFalse: [ PRCConnectionClosed signal: 'RPC connection closed' ].
		installedCommands ifNil: [ installedCommands := IdentityDictionary new ].
		installedCommands at: aClass ifAbsentPut: [
			candidate := self objectFor: (self
				call: 'Command.lookup'
				with: (Dictionary newFrom: { 'name' -> aClass name asString })
				timeoutMilliseconds: 10000).
			candidate ifNil: [
				bytes := PRCCommandExporter export: aClass.
				bytes size > 250000 ifTrue: [ self error: 'Command payload exceeds the copy budget' ].
				candidate := self objectFor: (self
					call: 'Command.install'
					with: (Dictionary newFrom: {
						'name' -> aClass name asString.
						'bytes' -> bytes.
						'wordSize' -> Smalltalk wordSize.
						'pharoMajor' -> SystemVersion current major.
						'baseSlots' -> PRCRemoteCommand allInstVarNames asArray })
					timeoutMilliseconds: 10000) ].
			self isRunning ifFalse: [ PRCConnectionClosed signal: 'RPC connection closed' ].
			candidate ] ]
]

{ #category : '*PulsarRemoteRPC-Client' }
PRCConnection >> isInBlockingUICallback [
	"Inspect this process, not the physical GIL thread shared while callbacks yield."
	| context remaining callbackMethod |

	GRunLoop current ifNil: [ ^ false ].
	GQueueIdle uniqueInstance isProcessingQueue ifTrue: [ ^ true ].
	callbackMethod := GCallback methodDictionary at: #valueWithArguments:.
	context := thisContext sender.
	remaining := 256.
	[ context notNil and: [ remaining > 0 ] ] whileTrue: [
		context method == callbackMethod ifTrue: [ ^ true ].
		context := context sender.
		remaining := remaining - 1 ].
	^ false
]
