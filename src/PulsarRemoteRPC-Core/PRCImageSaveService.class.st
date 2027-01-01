"
A server-owned, two-phase image save operation. It reserves a save for one client, stops owned RPC resources before snapshotting, then restarts the listener and exposes a completion receipt.

At commit it takes ownership of the saving connection's anonymous command dictionary. A matching completion request hands that dictionary to the reconnecting session without retransmission. Cancellation before commit keeps the original registry; an unclaimed handoff is released when the server stops or another save is prepared. A resumed saved image discards the interrupted handoff and never restarts its old listener.
"
Class {
	#name : 'PRCImageSaveService',
	#superclass : 'Object',
	#instVars : [
		'server',
		'lock',
		'owner',
		'ticket',
		'state',
		'imagePath',
		'port',
		'errorText',
		'worker',
		'retainedCommandClasses'
	],
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'instance creation' }
PRCImageSaveService class >> on: aServer [

	^ self new
		server: aServer;
		yourself
]

{ #category : 'validation' }
PRCImageSaveService >> assertCanSaveFor: aSession [
	| sessions diagnostics |

	sessions := server sessions.
	(sessions size = 1 and: [ sessions first == aSession ])
		ifFalse: [ self error: 'Close other RPC clients before saving this image' ].
	self rpcResourcesAreExclusive
		ifFalse: [ self error: 'Other RPC servers or connections are active in the target image' ].
	self liveSocketCount = 2 ifFalse: [
		self error: 'Other application sockets are active in the target image; close them before saving' ].
	diagnostics := aSession diagnostics.
	((diagnostics at: 'activeInteractive') + (diagnostics at: 'activeBulk') +
		(diagnostics at: 'activeNested')) > 1
		ifTrue: [ self error: 'Wait for target evaluations to finish before saving' ].
	#('queuedInteractive' 'queuedBulk' 'pending') do: [ :each |
		(diagnostics at: each) = 0
			ifFalse: [ self error: 'Wait for pending target operations before saving' ] ].
	aSession debugSessions ifNotEmpty: [
		self error: 'Close target debug sessions before saving' ]
]

{ #category : 'saving' }
PRCImageSaveService >> cancelPreparedFor: aSession ticket: aTicket [

	lock critical: [
		(state = 'prepared' and: [ owner == aSession and: [ ticket = aTicket ] ])
			ifTrue: [
				owner := nil.
				state := 'cancelled' ] ]
]

{ #category : 'saving' }
PRCImageSaveService >> commit: aTicket from: aSession [
	| process receipt |

	receipt := lock critical: [
		(ticket = aTicket and: [ state = 'prepared' and: [ owner == aSession ] ])
			ifFalse: [ self error: 'Invalid or expired image-save reservation' ].
		[ self assertCanSaveFor: aSession ]
			on: Error do: [ :e |
				owner := nil.
				state := 'failed'.
				errorText := e messageText.
				^ self receipt ].
		retainedCommandClasses := aSession detachCommandClasses.
		state := 'saving'.
		owner := nil.
		process := [ self performSave ] newProcess.
		process priority: Processor userBackgroundPriority.
		worker := process.
		self receipt ].
	process resume.
	^ receipt
]

{ #category : 'initialization' }
PRCImageSaveService >> initialize [

	super initialize.
	lock := Mutex new.
	state := 'idle'
]

{ #category : 'registration' }
PRCImageSaveService >> installOn: aDispatcher [

	aDispatcher register: 'Image.prepareSave' withSessionDo: [ :parameters :session |
		self prepareFor: session ].
	aDispatcher register: 'Image.commitSave' withSessionDo: [ :parameters :session |
		self commit: (parameters at: 'ticket') from: session ].
	aDispatcher register: 'Image.cancelSave' withSessionDo: [ :parameters :session |
		self cancelPreparedFor: session ticket: (parameters at: 'ticket').
		self statusFor: (parameters at: 'ticket') from: session ].
	aDispatcher register: 'Image.saveStatus' withSessionDo: [ :parameters :session |
		self statusFor: (parameters at: 'ticket') from: session ]
]

{ #category : 'validation' }
PRCImageSaveService >> liveSocketCount [

	^ Socket allSubInstances count: [ :each |
		[ each isValid ] on: SocketError do: [ :e | false ] ]
]

{ #category : 'saving' }
PRCImageSaveService >> performSave [
	| resuming |

	resuming := false.
	[
		[
			server stop.
			self waitForRPCQuiescence.
			resuming := self takeSnapshot = #resuming.
			lock critical: [
				resuming ifTrue: [ retainedCommandClasses := nil ].
				state := resuming ifTrue: [ 'interrupted' ] ifFalse: [ 'saved' ] ]
		] on: Error do: [ :e |
			lock critical: [
				state := 'failed'.
				errorText := e messageText ] ].
		resuming ifFalse: [
			[ server startOnPort: port ]
				on: Error do: [ :e |
					lock critical: [
						state := 'failed'.
						retainedCommandClasses := nil.
						errorText := 'Could not restart the target RPC listener: ' , e messageText ] ] ]
	] ensure: [
		lock critical: [
			owner := nil.
			worker := nil ] ]
]

{ #category : 'saving' }
PRCImageSaveService >> prepareFor: aSession [
	| currentTicket receipt |

	receipt := lock critical: [
		(#('prepared' 'saving') includes: state)
			ifTrue: [ self error: 'An image save is already in progress' ].
		self assertCanSaveFor: aSession.
		retainedCommandClasses := nil.
		owner := aSession.
		ticket := UUID new asString.
		currentTicket := ticket.
		imagePath := Smalltalk imagePath.
		port := server port.
		errorText := ''.
		state := 'prepared'.
		self receipt ].
	aSession addOnClose: [
		self cancelPreparedFor: aSession ticket: currentTicket ].
	^ receipt
]

{ #category : 'accessing' }
PRCImageSaveService >> receipt [

	^ Dictionary newFrom: {
		'version' -> 1.
		'ticket' -> ticket.
		'path' -> imagePath.
		'port' -> port.
		'state' -> state.
		'error' -> (errorText ifNil: [ '' ]) }
]

{ #category : 'saving' }
PRCImageSaveService >> releasePendingCommands [

	lock critical: [
		state = 'saving' ifFalse: [
			retainedCommandClasses := nil ] ]
]

{ #category : 'testing' }
PRCImageSaveService >> rpcResourcesAreExclusive [
	| health |

	health := PRCSystemHealth report.
	^ (health at: 'servers') = 1 and: [ (health at: 'liveSessions') = 1 ]
]

{ #category : 'initialization' }
PRCImageSaveService >> server: aServer [

	server := aServer
]

{ #category : 'accessing' }
PRCImageSaveService >> statusFor: aTicket [

	^ lock critical: [
		(ticket notNil and: [ ticket = aTicket ])
			ifFalse: [ self error: 'Unknown image-save reservation' ].
		self receipt ]
]

{ #category : 'saving' }
PRCImageSaveService >> statusFor: aTicket from: aSession [

	^ lock critical: [
		(ticket notNil and: [ ticket = aTicket ]) ifFalse: [
			self error: 'Unknown image-save reservation' ].
		((#('saved' 'failed') includes: state) and: [
			retainedCommandClasses notNil ]) ifTrue: [
				aSession adoptCommandClasses: retainedCommandClasses.
				retainedCommandClasses := nil ].
		self receipt ]
]

{ #category : 'saving' }
PRCImageSaveService >> takeSnapshot [
	| operation |

	operation := Smalltalk snapshot: true andQuit: false.
	operation isImageStarting ifTrue: [ ^ #resuming ].
	operation hasSavedSuccessfully
		ifFalse: [ self error: 'The target image snapshot failed' ].
	^ #saved
]

{ #category : 'saving' }
PRCImageSaveService >> waitForRPCQuiescence [
	| deadline health |

	deadline := Time millisecondClockValue + 5000.
	[
		health := PRCSystemHealth report.
		((#('liveSessions' 'servers' 'prcLoopProcesses' 'changeServicesListening')
			allSatisfy: [ :each | (health at: each) = 0 ]) and: [
				self liveSocketCount = 0 ])
			ifTrue: [ ^ self ].
		Time millisecondClockValue >= deadline
			ifTrue: [ self error: 'Target RPC resources or sockets did not stop; image was not saved' ].
		(Delay forMilliseconds: 10) wait
	] repeat
]
