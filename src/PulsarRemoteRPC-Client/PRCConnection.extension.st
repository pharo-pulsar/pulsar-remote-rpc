Extension { #name : 'PRCConnection' }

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
