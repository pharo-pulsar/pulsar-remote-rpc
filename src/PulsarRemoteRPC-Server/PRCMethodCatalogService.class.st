"
Optional target-side method catalog and guarded editing service. List direct selectors or protocols on either class side as one snapshot, read current source plus SHA-256 revision, then supply that revision to compile or remove. A conflict leaves the newer source intact. The compile mutex serializes edits through this service, not every possible compiler in the image.

Target image:
    PRCMethodCatalogService installOn: server dispatcher.

Client image:
    classRef := remote call: 'Classes.resolve' with: 'Object' timeoutMilliseconds: 3000.
    request := Dictionary newFrom: { 'class' -> classRef. 'side' -> 'instance'. 'selector' -> 'yourself' }.
    read := remote call: 'Methods.read' with: request timeoutMilliseconds: 3000.

Methods.open and Methods.protocols return paged selector-name snapshots; Methods.source and Methods.read fetch the current body. Editing requires the selected class reference and side.
"
Class {
	#name : 'PRCMethodCatalogService',
	#superclass : 'Object',
	#instVars : [
		'selectorsBlock',
		'compileLock'
	],
	#category : 'PulsarRemoteRPC-Server',
	#package : 'PulsarRemoteRPC-Server'
}

{ #category : 'registration' }
PRCMethodCatalogService class >> installOn: aDispatcher [
	"Install the optional Methods.* handlers in the target image. A returned service instance owns the compile mutex used for guarded edits."
	^ self new installOn: aDispatcher
]

{ #category : 'compilation' }
PRCMethodCatalogService >> compile: source expected: expected selector: selector in: target [
	"Compare the read revision inside this service mutex, parse and check the selector, preserve the original protocol, then compile. Outside edits can still occur because the mutex belongs only to this service."
	| current parsed protocol updated |
	current := (target compiledMethodAt: selector) sourceCode.
	(self revisionFor: current) = expected ifFalse: [
		^ Dictionary newFrom: { 'ok' -> false. 'code' -> 'Conflict'.
			'message' -> 'Method source changed since it was read' } ].
	parsed := [ OCParser parseMethod: source ] on: Error do: [ :error |
		^ Dictionary newFrom: { 'ok' -> false. 'code' -> 'SyntaxError'.
			'message' -> error messageText } ].
	parsed selector = selector ifFalse: [
		^ Dictionary newFrom: { 'ok' -> false. 'code' -> 'SelectorMismatch'.
			'message' -> 'Compiled source must retain the selected selector' } ].
	protocol := (target protocolOfSelector: selector) name.
	[ target compile: source classified: protocol ] on: Error do: [ :error |
		^ Dictionary newFrom: { 'ok' -> false. 'code' -> 'CompileError'.
			'message' -> error messageText } ].
	updated := (target compiledMethodAt: selector) sourceCode.
	^ Dictionary newFrom: { 'ok' -> true. 'revision' -> (self revisionFor: updated) }
]

{ #category : 'operations' }
PRCMethodCatalogService >> compile: parameters in: session [
	"Validate source and revision, then compare and compile inside this service’s mutex. Answer a structured ok/revision result or a Conflict, SyntaxError, SelectorMismatch or CompileError result."
	| target selector source expected |
	target := self targetFor: parameters.
	selector := self selectorFrom: parameters in: target.
	source := parameters at: 'source' ifAbsent: [ nil ].
	expected := parameters at: 'expectedRevision' ifAbsent: [ nil ].
	(source isString and: [ expected isString and: [ expected size = 64 ] ])
		ifFalse: [ PRCInvalidParametersError signal: 'Expected source and a SHA-256 revision' ].
	^ compileLock critical: [
		self compile: source expected: expected selector: selector in: target ]
]

{ #category : 'compilation' }
PRCMethodCatalogService >> create: source classified: protocol in: target [
	| parsed selector updated |
	parsed := [ OCParser parseMethod: source ] on: Error do: [ :error |
		^ Dictionary newFrom: { 'ok' -> false. 'code' -> 'SyntaxError'.
			'message' -> error messageText } ].
	selector := parsed selector.
	(target selectors includes: selector) ifTrue: [
		^ Dictionary newFrom: { 'ok' -> false. 'code' -> 'AlreadyExists'.
			'message' -> 'Method is already defined on this side' } ].
	[ target compile: source classified: protocol ] on: Error do: [ :error |
		^ Dictionary newFrom: { 'ok' -> false. 'code' -> 'CompileError'.
			'message' -> error messageText } ].
	updated := (target compiledMethodAt: selector) sourceCode.
	^ Dictionary newFrom: { 'ok' -> true. 'selector' -> selector asString.
		'revision' -> (self revisionFor: updated) }
]

{ #category : 'operations' }
PRCMethodCatalogService >> create: parameters in: session [
	"Parse a new method on the requested class side, reject an existing direct selector, and compile under the requested protocol. Answer its selector and revision or a structured error."
	| target source protocol |
	target := self targetFor: parameters.
	source := parameters at: 'source' ifAbsent: [ nil ].
	protocol := parameters at: 'protocol' ifAbsent: [ nil ].
	((source isString and: [ source isEmpty not ])
		and: [ protocol isString and: [ protocol isEmpty not ] ])
		ifFalse: [ PRCInvalidParametersError signal: 'Expected method source and a protocol name' ].
	^ compileLock critical: [ self create: source classified: protocol in: target ]
]

{ #category : 'initialization' }
PRCMethodCatalogService >> initialize [
	super initialize.
	compileLock := Mutex new.
	selectorsBlock := [ :aClass :side |
		(side = 'instance' ifTrue: [ aClass ] ifFalse: [ aClass class ]) selectors ]
]

{ #category : 'registration' }
PRCMethodCatalogService >> installOn: aDispatcher [
	aDispatcher
		register: 'Methods.open' withSessionDo: [ :parameters :session |
			self open: parameters in: session ];
		register: 'Methods.protocols' withSessionDo: [ :parameters :session |
			self protocols: parameters in: session ];
		register: 'Methods.source' withSessionDo: [ :parameters :session |
			self source: parameters in: session ];
		register: 'Methods.read' withSessionDo: [ :parameters :session |
			self read: parameters in: session ];
		register: 'Methods.compile' withSessionDo: [ :parameters :session |
			self compile: parameters in: session ];
		register: 'Methods.create' withSessionDo: [ :parameters :session |
			self create: parameters in: session ];
		register: 'Methods.remove' withSessionDo: [ :parameters :session |
			self remove: parameters in: session ].
	^ self
]

{ #category : 'operations' }
PRCMethodCatalogService >> open: parameters in: session [
	"Snapshot sorted direct selector strings for a class and instance or class side. An optional protocol string filters that snapshot. Export one array for bounded paging."
	| target aClass side protocol selectors names |
	target := self targetFor: parameters.
	aClass := parameters at: 'class'.
	side := parameters at: 'side'.
	protocol := parameters at: 'protocol' ifAbsent: [ nil ].
	(protocol isNil or: [ protocol isString and: [ protocol isEmpty not ] ])
		ifFalse: [ PRCInvalidParametersError signal: 'Expected a protocol name string' ].
	selectors := selectorsBlock value: aClass value: side.
	protocol ifNotNil: [
		selectors := selectors select: [ :selector |
			(target protocolOfSelector: selector) name asString = protocol ] ].
	names := (selectors
		collect: [ :selector | selector asString ]) asSortedCollection asArray.
	^ session export: names
]

{ #category : 'operations' }
PRCMethodCatalogService >> protocols: parameters in: session [
	| target names |
	target := self targetFor: parameters.
	names := ((target protocols collect: [ :each | each name asString ])
		asSortedCollection) asArray.
	^ session export: names
]

{ #category : 'operations' }
PRCMethodCatalogService >> read: parameters in: session [
	"Answer current method source and a SHA-256 revision token. Send the token back as expectedRevision for compile or remove to detect a source change."
	| target selector source |
	target := self targetFor: parameters.
	selector := self selectorFrom: parameters in: target.
	source := (target compiledMethodAt: selector) sourceCode.
	^ Dictionary newFrom: {
		'source' -> source. 'revision' -> (self revisionFor: source) }
]

{ #category : 'compilation' }
PRCMethodCatalogService >> remove: selector expected: expected in: target [
	| current |
	current := (target compiledMethodAt: selector) sourceCode.
	(self revisionFor: current) = expected ifFalse: [
		^ Dictionary newFrom: { 'ok' -> false. 'code' -> 'Conflict'.
			'message' -> 'Method source changed since it was read' } ].
	[ target removeSelector: selector ] on: Error do: [ :error |
		^ Dictionary newFrom: { 'ok' -> false. 'code' -> 'RemoveError'.
			'message' -> error messageText } ].
	^ Dictionary newFrom: { 'ok' -> true. 'selector' -> selector asString }
]

{ #category : 'operations' }
PRCMethodCatalogService >> remove: parameters in: session [
	"Resolve a direct selector and compare expectedRevision under the service mutex before removing it. A stale editor gets a Conflict instead of deleting newer source."
	| target expected selector |
	target := self targetFor: parameters.
	expected := parameters at: 'expectedRevision' ifAbsent: [ nil ].
	(expected isString and: [ expected size = 64 ])
		ifFalse: [ PRCInvalidParametersError signal: 'Expected a SHA-256 revision' ].
	^ compileLock critical: [
		selector := self selectorFrom: parameters in: target.
		self remove: selector expected: expected in: target ]
]

{ #category : 'revision' }
PRCMethodCatalogService >> revisionFor: source [
	^ (SHA256 hashMessage: source utf8Encoded) hex
]

{ #category : 'validation' }
PRCMethodCatalogService >> selectorFrom: parameters in: target [
	| name |
	name := parameters at: 'selector' ifAbsent: [ nil ].
	(name isString and: [ name isEmpty not ])
		ifFalse: [ PRCInvalidParametersError signal: 'Expected a selector string' ].
	^ target selectors
		detect: [ :each | each asString = name ]
		ifNone: [ PRCUnknownMethodError signal: 'Method is not defined on this side: ', name ]
]

{ #category : 'accessing' }
PRCMethodCatalogService >> selectorsBlock: aBlock [
	selectorsBlock := aBlock
]

{ #category : 'operations' }
PRCMethodCatalogService >> source: parameters in: session [
	| target selector |
	target := self targetFor: parameters.
	selector := self selectorFrom: parameters in: target.
	^ (target compiledMethodAt: selector) sourceCode
]

{ #category : 'validation' }
PRCMethodCatalogService >> targetFor: parameters [
	| aClass side |
	(parameters isKindOf: Dictionary)
		ifFalse: [ PRCInvalidParametersError signal: 'Invalid method catalog parameters' ].
	aClass := parameters at: 'class' ifAbsent: [ nil ].
	side := parameters at: 'side' ifAbsent: [ nil ].
	((aClass isKindOf: Class) and: [ side = 'instance' or: [ side = 'class' ] ])
		ifFalse: [ PRCInvalidParametersError signal: 'Expected a class reference and instance or class side' ].
	^ side = 'instance' ifTrue: [ aClass ] ifFalse: [ aClass class ]
]
