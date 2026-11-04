"Opt-in test failure capture, stack summaries, and frame values for session-owned live stops."
Class {
	#name : #PRCDebugService,
	#superclass : #Object,
	#instVars : [ 'stops', 'sessions', 'lock', 'pauseMilliseconds' ],
	#category : #'PulsarRemoteRPC-Debug',
	#package : #PulsarRemoteRPC
}

{ #category : #registration }
PRCDebugService class >> installOn: aDispatcher [
	^ self new installOn: aDispatcher
]

{ #category : #initialization }
PRCDebugService >> initialize [
	super initialize.
	stops := Dictionary new.
	sessions := IdentitySet new.
	lock := Mutex new.
	pauseMilliseconds := 60000
]

{ #category : #registration }
PRCDebugService >> installOn: aDispatcher [
	aDispatcher
		register: 'Debug.startTest' withSessionDo: [ :parameters :session |
			self startTest: parameters in: session ];
		register: 'Debug.stack' withSessionDo: [ :parameters :session |
			self stack: parameters in: session ];
		register: 'Debug.frame' withSessionDo: [ :parameters :session |
			self inspectFrame: parameters in: session ];
		register: 'Debug.release' withSessionDo: [ :identifier :session |
			self release: identifier in: session ].
	^ self
]

{ #category : #accessing }
PRCDebugService class >> maxStackPageItems [ ^ 32 ]

{ #category : #accessing }
PRCDebugService class >> maxStackFrames [ ^ 512 ]

{ #category : #accessing }
PRCDebugService class >> maxFrameVariables [ ^ 128 ]

{ #category : #accessing }
PRCDebugService class >> maxInlineValueBytes [ ^ 4096 ]

{ #category : #accessing }
PRCDebugService >> activeCount [
	^ lock critical: [ stops size ]
]

{ #category : #accessing }
PRCDebugService >> pauseMilliseconds: anInteger [
	(anInteger isInteger and: [ anInteger > 0 ])
		ifFalse: [ self error: 'Invalid debug pause duration' ].
	pauseMilliseconds := anInteger
]

{ #category : #operations }
PRCDebugService >> startTest: parameters in: session [
	| className selectorName testClass selector runId |
	(parameters isKindOf: Dictionary)
		ifFalse: [ self error: 'Expected debug test parameters' ].
	className := parameters at: 'class' ifAbsent: [ nil ].
	selectorName := parameters at: 'selector' ifAbsent: [ nil ].
	((className isString and: [ className isEmpty not ]) and: [
		selectorName isString and: [ selectorName isEmpty not ] ])
		ifFalse: [ self error: 'Expected test class and selector strings' ].
	testClass := Smalltalk allClasses
		detect: [ :each | each name asString = className ]
		ifNone: [ self error: 'Unknown test class: ', className ].
	(testClass inheritsFrom: TestCase)
		ifFalse: [ self error: 'Class is not a TestCase subclass' ].
	selector := testClass testSelectors
		detect: [ :each | each asString = selectorName ]
		ifNone: [ self error: 'Unknown test selector: ', selectorName ].
	session isRunning ifFalse: [ self error: 'RPC connection closed' ].
	self watch: session.
	runId := UUID new asString.
	[ self run: testClass selector: selector runId: runId in: session ]
		forkAt: Processor userBackgroundPriority.
	^ Dictionary newFrom: { 'runId' -> runId }
]

{ #category : #execution }
PRCDebugService >> run: testClass selector: selector runId: runId in: session [
	| result suite |
	result := PRCDebugTestResult new.
	result onCaseException: [ :exception :test |
		self pauseFor: exception test: test runId: runId in: session ].
	suite := TestSuite new.
	suite addTest: (testClass selector: selector).
	[ suite run: result.
		session isRunning ifTrue: [
			[ session notify: 'Debug.completed' with: (Dictionary newFrom: {
				'runId' -> runId.
				'class' -> testClass name asString.
				'selector' -> selector asString.
				'passed' -> result passedCount.
				'failures' -> result failures size.
				'errors' -> result errors size }) ]
				on: Error do: [ :ignored | ] ] ]
		on: Error do: [ :ignored | ]
]

{ #category : #execution }
PRCDebugService >> pauseFor: exception test: test runId: runId in: session [
	| stop identifier registered reason |
	identifier := UUID new asString.
	stop := PRCDebugStop identifier: identifier session: session
		context: exception signalerContext.
	registered := lock critical: [
		session isRunning ifFalse: [ false ] ifTrue: [
			stops at: identifier put: stop.
			true ] ].
	registered ifFalse: [ ^ self ].
	reason := (exception isKindOf: TestFailure) ifTrue: [ 'failure' ] ifFalse: [ 'error' ].
	[ session notify: 'Debug.stopped' with: (Dictionary newFrom: {
		'runId' -> runId. 'stopId' -> identifier.
		'class' -> test class name asString. 'selector' -> test selector asString.
		'reason' -> reason. 'message' -> exception messageText }) ]
		on: Error do: [ :ignored | self removeAndRelease: stop. ^ self ].
	stop waitForMilliseconds: pauseMilliseconds.
	self removeAndRelease: stop
]

{ #category : #operations }
PRCDebugService >> release: identifier in: session [
	| stop |
	(identifier isString and: [ identifier isEmpty not ])
		ifFalse: [ self error: 'Expected a debug stop ID string' ].
	stop := lock critical: [
		| found |
		found := stops at: identifier ifAbsent: [ self error: 'Unknown debug stop' ].
		found session == session ifFalse: [ self error: 'Debug stop belongs to another session' ].
		stops removeKey: identifier.
		found ].
	^ stop release
]

{ #category : #operations }
PRCDebugService >> stack: parameters in: session [
	| identifier start count |
	(parameters isKindOf: Dictionary)
		ifFalse: [ self error: 'Expected debug stack parameters' ].
	identifier := parameters at: 'stopId' ifAbsent: [ nil ].
	start := parameters at: 'start' ifAbsent: [ nil ].
	count := parameters at: 'count' ifAbsent: [ nil ].
	(identifier isString and: [ identifier isEmpty not ])
		ifFalse: [ self error: 'Expected a debug stop ID string' ].
	((start isInteger and: [ start between: 1 and: self class maxStackFrames + 1 ])
		and: [ count isInteger and: [ count > 0 ] ])
		ifFalse: [ self error: 'Invalid debug stack page range' ].
	^ lock critical: [
		| stop |
		stop := stops at: identifier ifAbsent: [ self error: 'Unknown debug stop' ].
		stop session == session ifFalse: [ self error: 'Debug stop belongs to another session' ].
		self stackFrom: start count: (count min: self class maxStackPageItems)
			for: stop ]
]

{ #category : #operations }
PRCDebugService >> inspectFrame: parameters in: session [
	| identifier index |
	(parameters isKindOf: Dictionary)
		ifFalse: [ self error: 'Expected debug frame parameters' ].
	identifier := parameters at: 'stopId' ifAbsent: [ nil ].
	index := parameters at: 'index' ifAbsent: [ nil ].
	(identifier isString and: [ identifier isEmpty not ])
		ifFalse: [ self error: 'Expected a debug stop ID string' ].
	(index isInteger and: [ index between: 1 and: self class maxStackFrames ])
		ifFalse: [ self error: 'Invalid debug frame index' ].
	^ lock critical: [
		| stop context |
		stop := stops at: identifier ifAbsent: [ self error: 'Unknown debug stop' ].
		stop session == session ifFalse: [ self error: 'Debug stop belongs to another session' ].
		context := self contextAt: index for: stop.
		self valuesFor: context index: index stop: stop in: session ]
]

{ #category : #inspection }
PRCDebugService >> contextAt: index for: stop [
	| context |
	context := stop context.
	1 to: index - 1 do: [ :ignored |
		context ifNil: [ self error: 'Unknown debug frame' ].
		context := context sender ].
	context ifNil: [ self error: 'Unknown debug frame' ].
	^ context
]

{ #category : #inspection }
PRCDebugService >> valuesFor: context index: index stop: stop in: session [
	| argumentValues argumentNames names localNames temporaries limited blockNode |
	argumentValues := context arguments.
	blockNode := context isBlockContext
		ifTrue: [ self blockNodeFor: context ]
		ifFalse: [ nil ].
	argumentNames := self argumentNamesFor: context blockNode: blockNode.
	names := [ context temporaryVariableNames ]
		on: Error do: [ :ignored | nil ].
	localNames := blockNode ifNil: [ nil ] ifNotNil: [
		blockNode body temporaries collect: [ :each | each name asString ] ].
	names ifNil: [
		limited := context numTemps - context numArgs > self class maxFrameVariables.
		temporaries := self unnamedTemporariesFor: context in: session ] ifNotNil: [
		names := names reject: [ :each | argumentNames includes: each asString ].
		limited := names size > self class maxFrameVariables.
		temporaries := (names first: (names size min: self class maxFrameVariables))
			collect: [ :each |
				self namedTemporary: each in: context
					localNames: localNames session: session ] ].
	^ Dictionary newFrom: {
		'stopId' -> stop identifier. 'index' -> index.
		'receiver' -> (self valueFor: context receiver in: session).
		'arguments' -> ((1 to: argumentValues size) collect: [ :position |
			Dictionary newFrom: {
				'index' -> position.
				'name' -> (argumentNames at: position).
				'value' -> (self valueFor: (argumentValues at: position) in: session) } ]) asArray.
		'temporaries' -> temporaries asArray.
		'variablesTruncated' -> limited }
]

{ #category : #inspection }
PRCDebugService >> argumentNamesFor: context blockNode: blockNode [
	| names |
	names := context isBlockContext
		ifTrue: [ blockNode ifNil: [ #() ] ifNotNil: [
			blockNode arguments collect: [ :each | each name asString ] ] ]
		ifFalse: [ [ context method argumentNames collect: [ :each | each asString ] ]
			on: Error do: [ :ignored | #() ] ].
	^ (1 to: context numArgs) collect: [ :position |
		names at: position ifAbsent: [ nil ] ]
]

{ #category : #inspection }
PRCDebugService >> blockNodeFor: context [
	| node |
	node := [ context sourceNode ]
		on: Error do: [ :ignored | nil ].
	(node isKindOf: OCBlockNode) ifTrue: [ ^ node ].
	node := [ context method sourceNodeForPC: context pc ]
		on: Error do: [ :ignored | nil ].
	1 to: 64 do: [ :ignored |
		node ifNil: [ ^ nil ].
		(node isKindOf: OCBlockNode) ifTrue: [ ^ node ].
		node := node parent ].
	^ nil
]

{ #category : #inspection }
PRCDebugService >> namedTemporary: name in: context localNames: localNames session: session [
	| value scope label |
	label := name asString.
	scope := context isBlockContext
		ifTrue: [ localNames ifNil: [ 'visible' ] ifNotNil: [
			(localNames includes: label)
				ifTrue: [ 'local' ] ifFalse: [ 'enclosing' ] ] ]
		ifFalse: [ 'local' ].
	value := [ context tempNamed: name ] on: Error do: [ :ignored |
		^ Dictionary newFrom: {
			'name' -> label. 'scope' -> scope. 'available' -> false. 'value' -> nil } ].
	^ Dictionary newFrom: {
		'name' -> label. 'scope' -> scope. 'available' -> true.
		'value' -> (self valueFor: value in: session) }
]

{ #category : #inspection }
PRCDebugService >> unnamedTemporariesFor: context in: session [
	| first last |
	first := context numArgs + 1.
	last := context numTemps min: first + self class maxFrameVariables - 1.
	^ (first to: last) collect: [ :slot |
		self unnamedTemporaryAt: slot in: context session: session ]
]

{ #category : #inspection }
PRCDebugService >> unnamedTemporaryAt: slot in: context session: session [
	| value |
	value := [ context tempAt: slot ] on: Error do: [ :ignored |
		^ Dictionary newFrom: {
			'name' -> nil. 'slot' -> slot. 'scope' -> 'slot'.
			'available' -> false. 'value' -> nil } ].
	^ Dictionary newFrom: {
		'name' -> nil. 'slot' -> slot. 'scope' -> 'slot'.
		'available' -> true.
		'value' -> (self valueFor: value in: session) }
]

{ #category : #inspection }
PRCDebugService >> valueFor: value in: session [
	(PRCObjectService isCopyValue: value) ifTrue: [
		(value isString or: [ value isKindOf: ByteArray ]) ifTrue: [
			value size > self class maxInlineValueBytes
				ifTrue: [ ^ session export: value ] ].
		([ (PRCCodec new encode: value) size <= self class maxInlineValueBytes ]
			on: Error do: [ :ignored | false ]) ifTrue: [ ^ value ] ].
	^ session export: value
]

{ #category : #paging }
PRCDebugService >> stackFrom: start count: count for: stop [
	| context index items truncated |
	context := stop context.
	index := 1.
	[ index < start and: [ context notNil ] ] whileTrue: [
		context := context sender.
		index := index + 1 ].
	context ifNil: [ index := start ].
	items := OrderedCollection new.
	[ context notNil and: [ index <= self class maxStackFrames and: [
		items size < count ] ] ] whileTrue: [
		items add: (self frameFor: context index: index).
		context := context sender.
		index := index + 1 ].
	truncated := context notNil and: [ index > self class maxStackFrames ].
	^ Dictionary newFrom: {
		'stopId' -> stop identifier. 'items' -> items asArray.
		'start' -> start. 'next' -> index.
		'done' -> (context isNil or: [ truncated ]).
		'truncated' -> truncated }
]

{ #category : #paging }
PRCDebugService >> frameFor: context index: index [
	| method methodClass pc source interval first last line |
	method := context method.
	methodClass := method methodClass.
	pc := context pc.
	first := nil.
	last := nil.
	line := nil.
	source := [ (method isKindOf: CompiledBlock)
		ifTrue: [ method sourceCode ]
		ifFalse: [ method sourceCodeOrNil ] ]
		on: Error do: [ :ignored | nil ].
	source ifNotNil: [
		interval := [ method rangeForPC: (context executedPC max: method initialPC) ]
			on: Error do: [ :ignored | nil ].
		(interval notNil and: [ interval first isInteger and: [
			interval last isInteger and: [
				(interval first between: 1 and: source size) and: [
					interval last >= interval first ] ] ] ]) ifTrue: [
			first := interval first.
			last := interval last min: source size.
			line := self lineAt: first in: source ] ].
	^ Dictionary newFrom: {
		'index' -> index.
		'class' -> (methodClass isMeta
			ifTrue: [ methodClass instanceSide name asString ]
			ifFalse: [ methodClass name asString ]).
		'side' -> (methodClass isMeta ifTrue: [ 'class' ] ifFalse: [ 'instance' ]).
		'selector' -> method selector asString.
		'block' -> context isBlockContext.
		'pc' -> pc.
		'sourceStart' -> first. 'sourceEnd' -> last. 'line' -> line }
]

{ #category : #paging }
PRCDebugService >> lineAt: position in: source [
	| line |
	line := 1.
	1 to: position - 1 do: [ :index |
		| character |
		character := source at: index.
		(character = Character cr or: [
			character = Character lf and: [
				index = 1 or: [ (source at: index - 1) ~= Character cr ] ] ])
			ifTrue: [ line := line + 1 ] ].
	^ line
]

{ #category : #lifecycle }
PRCDebugService >> removeAndRelease: stop [
	lock critical: [
		(stops at: stop identifier ifAbsent: [ nil ]) == stop
			ifTrue: [ stops removeKey: stop identifier ] ].
	stop release
]

{ #category : #lifecycle }
PRCDebugService >> watch: session [
	| added |
	added := lock critical: [
		(sessions includes: session) ifTrue: [ false ] ifFalse: [
			sessions add: session.
			true ] ].
	added ifTrue: [ session addOnClose: [ self releaseStopsFor: session ] ]
]

{ #category : #lifecycle }
PRCDebugService >> releaseStopsFor: session [
	| owned |
	owned := lock critical: [
		sessions remove: session ifAbsent: [ ].
		owned := (stops values select: [ :each | each session == session ]) asArray.
		owned do: [ :each | stops removeKey: each identifier ].
		owned ].
	owned do: [ :each | each release ]
]
