"
A client-side handle on one live debug session running in a peer image.

When a request handled by another Pharo image fails while it is debuggable, the peer can park the failing handler and announce the session instead of unwinding it. This class represents that announcement on the calling side: it carries the session identity, ties the session to the pending request, and exposes the peer's stack as a chain of PRCRemoteContext frames. It exists so a Pulsar image can inspect and drive a failure in another image through its ordinary debugger, while the original request stays suspended.

Its responsibilities are to fetch stack pages and frame values on demand, forward the operations the peer advertises — stepping, restart, forced return, proceed, and terminate — report whether the session is still live and steppable, and open the Pulsar debugger on the session. It also retains the failed request's class, selector, and failure message, together with a printable label used when presenting the session.

Sessions are created by PRCConnection when the peer announces `Debug.started`, and an automatically debugged call exposes its session through PRCRemoteError. `PRCConnection>>openDebuggerOnDebugStarted` is the usual way to enable both at once. The live execution itself belongs to the peer: a PRCDebugSession owns the suspended process and PRCDebugSessionService exposes it over the connection. This handle only controls it. PRCRemoteContext supplies frame metadata and values, while PRCRemoteDebugger and PRCRemoteContextModel present it in the Pulsar debugger.

A session stays live until the handler is proceeded, terminated, or forced to return; only then does it consider itself ended and answer an empty stack. Frame data is fetched lazily and cached, and stepping invalidates the cache because the stack has moved. A lost connection makes further calls fail and ends the session in practice. Capabilities are negotiated with the peer, so stepping is not available on every session.

```smalltalk
connection openDebuggerOnDebugStarted.
```

For a direct failure, the session is reached through the error:

```smalltalk
error debugSession ifNotNil: [ :session |
    session isLive ifTrue: [ session openDebugger ] ].
```
"
Class {
	#name : 'PRCRemoteDebugSession',
	#superclass : 'Object',
	#instVars : [
		'identifier',
		'connection',
		'capabilities',
		'requestId',
		'label',
		'className',
		'selector',
		'message',
		'frames',
		'ended',
		'failureClass',
		'failureSelector',
		'announcer',
		'lifecycleLock'
	],
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'instance creation' }
PRCRemoteDebugSession class >> on: parameters connection: aConnection [
	^ self new
		initializeOn: parameters connection: aConnection;
		yourself
]

{ #category : 'private' }
PRCRemoteDebugSession >> announcer [

	^ announcer ifNil: [ announcer := Announcer new ]
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> buildFramesFrom: aCollection [
	| built |
	built := aCollection collect: [ :each | PRCRemoteContext on: self descriptor: each ].
	built doWithIndex: [ :each :position |
		position < built size ifTrue: [ each next: ( built at: position + 1 ) ].
		each homeFrameId ifNotNil: [ :id |
			each activeHome: ( built detect: [ :candidate | candidate frameId = id ] ifNone: [ nil ] ) ] ].
	^ built
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> capabilities [
	^ capabilities
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> className [
	^ className
]

{ #category : 'operations' }
PRCRemoteDebugSession >> clear [
	"Closing the presenter may clear frames, but must not abandon a live peer session."

	ended ifFalse: [ self terminate ].
	frames := #()
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> connection [
	^ connection
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> context [
	^ self interruptedContext
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> exception [
	"Answer a local error carrying this session, for tools that ask the
	 session for its exception."
	| error |
	error := PRCRemoteError
		code: 'RemoteDebugging'
		message: ( message ifNil: [ 'Remote debugging session' ] )
		failureId: nil owner: nil connection: connection.
	error remoteSession: self.
	^ error
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> fetchFrames [
	| result items all start done |
	all := OrderedCollection new.
	start := 1.
	done := false.
	[ done ] whileFalse: [
		result := self sessionCall: 'Debug.sessionStack'
			with: (Dictionary newFrom: { 'start' -> start. 'count' -> 32 }).
		items := result at: 'items' ifAbsent: [ #() ].
		all addAll: items.
		start := result at: 'next' ifAbsent: [ start + items size ].
		done := (result at: 'done' ifAbsent: [ true ]) or: [ items isEmpty ] ].
	^ self buildFramesFrom: all
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> frameValuesAt: aFrameId [
	^ self sessionCall: 'Debug.sessionFrame'
		with: (Dictionary newFrom: { 'frameId' -> aFrameId })
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> frames [
	"Do not republish a fetch that completed after the session ended."
	| cached fetched |

	cached := self lifecycleLock critical: [
		ended ifTrue: [ #() ] ifFalse: [ frames ] ].
	cached ifNotNil: [ ^ cached ].
	fetched := self fetchFrames.
	^ self lifecycleLock critical: [
		ended
			ifTrue: [ #() ]
			ifFalse: [ frames ifNil: [ frames := fetched ] ] ]
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> identifier [
	^ identifier
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> includesCapability: aSymbol [
	^ capabilities includes: aSymbol
]

{ #category : 'initialization' }
PRCRemoteDebugSession >> initializeOn: parameters connection: aConnection [

	connection := aConnection.
	identifier := parameters at: 'sessionId' ifAbsent: [ nil ].
	requestId := parameters at: 'requestId' ifAbsent: [ nil ].
	capabilities := parameters at: 'capabilities' ifAbsent: [ #() ].
	className := parameters at: 'class' ifAbsent: [ '' ].
	selector := parameters at: 'selector' ifAbsent: [ '' ].
	failureClass := parameters at: 'failureClass' ifAbsent: [ className ].
	failureSelector := parameters at: 'failureSelector' ifAbsent: [ selector ].
	message := parameters at: 'message' ifAbsent: [ '' ].
	label := 'Remote: ' , failureClass , '>>' , failureSelector.
	lifecycleLock := Mutex new.
	ended := false.
	frames := nil.
	connection ifNotNil: [ connection registerRemoteDebugSession: self ].
	^ self
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> interruptedContext [
	^ self frames ifEmpty: [ nil ] ifNotEmpty: [ :each | each first ]
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> interruptedProcess [
	^ nil
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> isContextPostMortem: aContext [
	^ false
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> isInterruptedContextDead [
	^ self isLive not
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> isInterruptedContextDoesNotUnderstand [
	"Answer whether the frozen failure came from a missing selector. The
	 peer's signaler selector or the failure message are the only clues we
	 have without a live remote context."
	| selectorName |
	selectorName := selector ifNil: [ '' ].
	^ ( #( 'doesNotUnderstand:' 'handleDoesNotUnderstand:to:' ) includes: selectorName asString )
		or: [ message isString and: [ message includesSubstring: 'Message not understood' ] ]
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> isInterruptedContextPostMortem [
	^ false
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> isLive [
	^ ended not
]

{ #category : 'private' }
PRCRemoteDebugSession >> lifecycleLock [

	^ lifecycleLock ifNil: [ lifecycleLock := Mutex new ]
]

{ #category : 'lifecycle' }
PRCRemoteDebugSession >> markEnded [
	"Release ownership and announce the live-to-ended transition once."
	| didEnd |

	didEnd := self lifecycleLock critical: [
		ended
			ifTrue: [ false ]
			ifFalse: [
				ended := true.
				frames := #().
				true ] ].
	didEnd ifFalse: [ ^ self ].
	connection ifNotNil: [
		connection forgetDebugCleanup: self.
		connection forgetRemoteDebugSession: self ].
	announcer ifNotNil: [
		announcer announce: (PRCRemoteDebugSessionEnded new
			session: self;
			yourself) ].
	^ self
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> message [
	^ message
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> name [
	^ label
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> name: aString [ 
	
	label := aString
]

{ #category : 'private' }
PRCRemoteDebugSession >> notifyRemoteCompileError: aString notifying: anInteractionModel [
	| message |
	message := aString ifNil: [ 'Remote compile failed' ].
	anInteractionModel ifNotNil: [
		[ anInteractionModel notify: message asString at: 1 in: nil ]
			on: Error do: [ :ignored | nil ] ].
	^ false
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> openDebugger [
	"Marshal creation to the UI process and recheck after any queued delay."
	| application presenter |

	self isLive ifFalse: [ ^ nil ].
	application := PulsarApplication running ifNil: [ PulsarApplication new ].
	application defer: [
		self isLive ifTrue: [
			presenter := PRCRemoteDebugger newApplication: application.
			presenter session: self.
			presenter open ] ].
	^ presenter
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> printOn: stream [

	super printOn: stream.
	stream nextPutAll: '(' , identifier printString , ')'
]

{ #category : 'operations' }
PRCRemoteDebugSession >> proceed [
	"Do not pretend an ambiguous command failure proves the peer session ended."

	self sessionCall: 'Debug.sessionProceed' with: #().
	self markEnded
]

{ #category : 'operations' }
PRCRemoteDebugSession >> recompileMethodTo: aString inContext: aContext notifying: anInteractionModel force: aBoolean [
	"Compile the method of the selected remote frame on the peer, preserving its
	 selector and protocol. Answer true on success so the caller restarts the
	 frame. A stale revision is re-read and retried once; compile errors are
	 shown in the editor."
	| class side selector baseSource expected parameters result message |
	
	self isLive ifFalse: [ ^ false ].
	
	baseSource := aContext sourceCode.
	baseSource ifNil: [ ^ self notifyRemoteCompileError: 'The remote method source is unavailable' notifying: anInteractionModel ].
	class := self remoteClassFor: aContext.
	class ifNil: [ ^ self notifyRemoteCompileError: 'Unknown remote class: ' , aContext className notifying: anInteractionModel ].
	side := aContext side asString.
	selector := aContext selector asString.
	expected := ( SHA256 hashMessage: baseSource utf8Encoded ) hex.
	parameters := Dictionary newFrom: {
		'class' -> class. 'side' -> side. 'selector' -> selector.
		'source' -> aString. 'expectedRevision' -> expected }.
	result := [ connection call: 'Methods.compile' with: parameters timeoutMilliseconds: 15000 ]
		on: Error do: [ :error | ^ self notifyRemoteCompileError: error messageText notifying: anInteractionModel ].
	( result isKindOf: Dictionary ) ifFalse: [
		^ self notifyRemoteCompileError: 'Invalid remote compile result' notifying: anInteractionModel ].
	( result at: 'ok' ifAbsent: [ false ] ) ifTrue: [ ^ true ].
	( result at: 'code' ifAbsent: [ '' ] ) = 'Conflict' ifTrue: [
		| read |
		read := [ connection call: 'Methods.read' with: ( Dictionary newFrom: {
			'class' -> class. 'side' -> side. 'selector' -> selector } ) timeoutMilliseconds: 15000 ]
			on: Error do: [ :error | nil ].
		read ifNotNil: [
			parameters at: 'expectedRevision' put: ( read at: 'revision' ifAbsent: [ expected ] ).
			result := [ connection call: 'Methods.compile' with: parameters timeoutMilliseconds: 15000 ]
				on: Error do: [ :error | nil ].
			( result isKindOf: Dictionary ) ifTrue: [
				( result at: 'ok' ifAbsent: [ false ] ) ifTrue: [ ^ true ] ] ] ].
	
	message := ( result isKindOf: Dictionary )
		ifTrue: [ 
			(result 
				at: 'message' 
				ifAbsent: [ result at: 'code' ifAbsent: [ 'Remote compile failed' ] ] ) asString ]
		ifFalse: [ 'Remote compile failed' ].
		
	^ self notifyRemoteCompileError: message notifying: anInteractionModel
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> refreshFrames [

	self lifecycleLock critical: [
		frames := ended ifTrue: [ #() ] ifFalse: [ nil ] ].
	^ self
]

{ #category : 'private' }
PRCRemoteDebugSession >> remoteClassFor: aContext [
	| name |
	name := aContext className.
	name ifNil: [ ^ nil ].
	^ connection remoteClassNamed: name ifAbsent: [
		connection objectFor: ( connection call: 'Classes.resolve' with: name timeoutMilliseconds: 5000 ) ]
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> requestId [
	^ requestId
]

{ #category : 'operations' }
PRCRemoteDebugSession >> restart: aContext [
	"Edit/restart parity with the local debugger: a block frame restarts its
	 home method activation, a method frame restarts itself."
	| target |
	target := ( aContext isBlockContext and: [ aContext activeHome notNil ] )
		ifTrue: [ aContext activeHome ]
		ifFalse: [ aContext ].
	self sessionCall: 'Debug.sessionRestart'
		with: ( Dictionary newFrom: { 'frameId' -> target frameId } ).
	self refreshFrames.
	^ self
]

{ #category : 'lifecycle' }
PRCRemoteDebugSession >> retryTermination [
	"Only termination is retried. Status resolves an earlier command's unknown outcome."
	| status parameters |

	ended ifTrue: [ connection forgetDebugCleanup: self. ^ self ].
	connection isRunning ifFalse: [ ^ self markEnded ].
	parameters := Dictionary newFrom: { 'sessionId' -> identifier }.
	[
		status := connection call: 'Debug.sessionStatus' with: parameters timeoutMilliseconds: 1000.
		(status == true or: [ status == false ])
			ifFalse: [ PRCMessageError signal: 'Invalid remote debug session status' ].
		status ifTrue: [
			connection call: 'Debug.sessionTerminate' with: parameters timeoutMilliseconds: 1000 ].
		self markEnded
	] on: Error do: [ :e |
		connection isRunning ifFalse: [ self markEnded ] ]
]

{ #category : 'operations' }
PRCRemoteDebugSession >> returnExpression: aString from: aContext [
	self sessionCall: 'Debug.sessionReturn'
		with: ( Dictionary newFrom: { 'frameId' -> aContext frameId. 'expression' -> aString } ).
	self markEnded
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> selectedCodeRangeForContext: aContext [
	| start end |
	start := aContext sourceStart.
	end := aContext sourceEnd.
	(start isInteger and: [ end isInteger and: [ end >= start ] ])
		ifFalse: [ ^ nil ].
	^ start to: end
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> selector [
	^ selector
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> sessionCall: aMethod with: aDictionary [
	| parameters |

	self isLive ifFalse: [ PRCDebugSessionNotLive signal: 'Remote debug session is no longer live' ].
	parameters := Dictionary new.
	parameters at: 'sessionId' put: identifier.
	aDictionary keysAndValuesDo: [ :key :value | parameters at: key put: value ].
	^ [ connection call: aMethod with: parameters timeoutMilliseconds: 15000 ]
		on: Error
		do: [ :e |
			connection isRunning ifFalse: [ self markEnded ].
			e pass ]
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> stack [
	^ self frames
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> stackOfSize: size [
	| all |
	all := self frames.
	^ all first: ( size min: all size )
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> stepInto: aContext [
	self sessionCall: 'Debug.sessionStepInto'
		with: (Dictionary newFrom: { 'frameId' -> aContext frameId }).
	self refreshFrames.
	^ self
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> stepOver: aContext [
	self sessionCall: 'Debug.sessionStepOver'
		with: (Dictionary newFrom: { 'frameId' -> aContext frameId }).
	self refreshFrames.
	^ self
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> stepThrough: aContext [
	self sessionCall: 'Debug.sessionStepThrough'
		with: (Dictionary newFrom: { 'frameId' -> aContext frameId }).
	self refreshFrames.
	^ self
]

{ #category : 'accessing' }
PRCRemoteDebugSession >> supportsStepping [
	^ self includesCapability: #stepOver
]

{ #category : 'operations' }
PRCRemoteDebugSession >> terminate [

	ended ifTrue: [ ^ self ].
	[
		self sessionCall: 'Debug.sessionTerminate' with: #().
		self markEnded
	] on: Error do: [ :e |
		connection retainDebugCleanup: self ]
]

{ #category : 'announcements' }
PRCRemoteDebugSession >> unsubscribe: anObject [

	self lifecycleLock critical: [
		announcer ifNotNil: [ announcer unsubscribe: anObject ] ]
]

{ #category : 'announcements' }
PRCRemoteDebugSession >> when: anAnnouncementClass send: aSelector to: anObject [

	^ self lifecycleLock critical: [
		self announcer when: anAnnouncementClass send: aSelector to: anObject ]
]
