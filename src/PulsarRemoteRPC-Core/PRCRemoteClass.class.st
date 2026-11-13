"
I am the local stand-in for a class that lives in the peer image.

I answer the class protocol that local tools use as a compile or completion context (compiler, selectors, instance and class variables, shared pools) from a catalog fetched once from the owning image, so completion and styling heuristics can run entirely in this image against the peer class data. My compiler is a local OpalCompiler and variable lookup stays local; nothing that takes a block is forwarded for those paths.

Everything outside that local surface is forwarded to the real class in the owning image, so full class behavior remains available.
"
Class {
	#name : 'PRCRemoteClass',
	#superclass : 'PRCRemoteObject',
	#instVars : [
		'catalog',
		'catalogFetchedAt',
		'catalogLoading',
		'catalogWait',
		'catalogMutex'
	],
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'accessing' }
PRCRemoteClass >> allInstVarNames [
	^ self catalogSymbolsAt: 'allInstVarNames'
]

{ #category : 'accessing' }
PRCRemoteClass >> allSuperclasses [
	| result current |
	result := OrderedCollection new.
	current := self superclass.
	[ current notNil ] whileTrue: [
		result add: current.
		current := current superclass ].
	^ result asArray
]

{ #category : 'accessing' }
PRCRemoteClass >> bindingClassVariableNames [
	^ self catalog at: 'bindingClassVariableNames' ifAbsent: [ #() ]
]

{ #category : 'accessing' }
PRCRemoteClass >> bindingInstanceVariableNames [
	^ self catalog at: 'bindingInstanceVariableNames' ifAbsent: [ #() ]
]

{ #category : 'accessing' }
PRCRemoteClass >> bindingSharedPoolBindingNames [
	| names |
	names := self catalog at: 'bindingSharedPoolBindingNames' ifAbsent: [ '' ].
	names isEmpty ifTrue: [ ^ #() ].
	^ names substrings: ','
]

{ #category : 'accessing' }
PRCRemoteClass >> catalog [
	"Answer the cached class catalog. A catalog older than the connection TTL is served as is, and a background refresh is scheduled so latency stays out of the keystroke path."
	| value |
	self ensureCatalogCache.
	value := catalogMutex critical: [ catalog ].
	value ifNil: [ ^ self loadCatalog ].
	self isCatalogExpired ifTrue: [ self prcConnection prefetchCatalogFor: self ].
	^ value
]

{ #category : 'private' }
PRCRemoteClass >> catalogSymbolsAt: aKey [
	^ ( self catalog at: aKey ifAbsent: [ #() ] ) collect: [ :each | each asSymbol ]
]

{ #category : 'accessing' }
PRCRemoteClass >> catalogTtlMilliseconds [
	^ self prcConnection catalogTtlMilliseconds
]

{ #category : 'accessing' }
PRCRemoteClass >> class [
	"Answer the metaclass facade; a metaclass facade answers the local Metaclass. Warm the facade catalog in the background."
	| facade |
	self isMeta ifTrue: [ ^ Metaclass ].
	facade := self prcConnection
		remoteClassNamed: ( self name , ' class' )
		ifAbsent: [ self prcConnection invoke: self selector: #class arguments: #() ].
	self prcConnection prefetchCatalogFor: facade.
	^ facade
]

{ #category : 'accessing' }
PRCRemoteClass >> classSide [
	^ self class
]

{ #category : 'accessing' }
PRCRemoteClass >> classVarNames [
	^ self catalogSymbolsAt: 'classVarNames'
]

{ #category : 'accessing' }
PRCRemoteClass >> compiler [
	"A local compiler: the source text and the parse tree must stay in this image."
	^ PRCRemoteCompiler new
]

{ #category : 'printing' }
PRCRemoteClass >> displayString [
	^ self name asString
]

{ #category : 'private' }
PRCRemoteClass >> emptyCatalog [
	"Degraded catalog for peers that cannot answer Class.catalog: completion then runs locally with no remote suggestions instead of forwarding class messages into the peer."
	^ Dictionary newFrom: {
		'name' -> self name asString.
		'isMeta' -> ( self isMeta ifTrue: [ 1 ] ifFalse: [ 0 ] ).
		'superclassName' -> ''.
		'instVarNames' -> #().
		'allInstVarNames' -> #().
		'classVarNames' -> #().
		'sharedPoolNames' -> #().
		'selectors' -> #().
		'packageName' -> '' }
]

{ #category : 'private' }
PRCRemoteClass >> ensureCatalogCache [
	catalogMutex ifNotNil: [ ^ self ].
	self initializeCatalogCache
]

{ #category : 'accessing' }
PRCRemoteClass >> environmentBindings [
	^ self prcConnection environmentBindingsFor: self
]

{ #category : 'accessing' }
PRCRemoteClass >> environmentKey [
	^ self catalog at: 'environmentKey' ifAbsent: [ '' ]
]

{ #category : 'private' }
PRCRemoteClass >> fetchCatalogNow [
	"Fetch the catalog. A peer that cannot answer (older image, missing service) degrades to an empty catalog instead of faulting the caller; the TTL retries later."
	| value |
	value := [ self prcConnection
		call: 'Class.catalog'
		with: ( Dictionary newFrom: { 'receiver' -> self prcReference } )
		timeoutMilliseconds: 3000 ]
		on: Error do: [ :error | self emptyCatalog ].
	catalogMutex critical: [
		catalog := value.
		catalogFetchedAt := Time millisecondClockValue ].
	^ value
]

{ #category : 'testing' }
PRCRemoteClass >> hasBindingThatBeginsWith: aString [
	"Mirror Class>>hasBindingThatBeginsWith: locally: slots, own class variables, shared pools (with nested pools) and the owning image environment, in that order."
	| prefix |
	prefix := aString asString.
	( self bindingInstanceVariableNames anySatisfy: [ :each | each beginsWith: prefix ] ) ifTrue: [ ^ true ].
	( self bindingClassVariableNames anySatisfy: [ :each | each beginsWith: prefix ] ) ifTrue: [ ^ true ].
	( self bindingSharedPoolBindingNames anySatisfy: [ :each | each beginsWith: prefix ] ) ifTrue: [ ^ true ].
	^ self environmentBindings hasBindingBeginningWith: prefix
]

{ #category : 'testing' }
PRCRemoteClass >> hasCatalog [
	self ensureCatalogCache.
	^ catalogMutex critical: [ catalog notNil ]
]

{ #category : 'testing' }
PRCRemoteClass >> inheritsFrom: aBehavior [
	^ self allSuperclasses includes: aBehavior
]

{ #category : 'initializing' }
PRCRemoteClass >> initializeCatalogCache [
	catalogMutex := Mutex new.
	catalogWait := Semaphore new.
	catalogLoading := false
]

{ #category : 'accessing' }
PRCRemoteClass >> instVarNames [
	^ self catalogSymbolsAt: 'instVarNames'
]

{ #category : 'accessing' }
PRCRemoteClass >> instanceSide [
	^ self isMeta ifTrue: [ super instanceSide ] ifFalse: [ self ]
]

{ #category : 'accessing' }
PRCRemoteClass >> invalidateCatalog [
	"Drop the cached catalog; the next use loads a fresh one."
	self ensureCatalogCache.
	catalogMutex critical: [ catalog := nil. catalogFetchedAt := nil ]
]

{ #category : 'testing' }
PRCRemoteClass >> isBehavior [
	^ true
]

{ #category : 'testing' }
PRCRemoteClass >> isCatalogExpired [
	catalogFetchedAt ifNil: [ ^ true ].
	^ ( Time millisecondClockValue - catalogFetchedAt ) > self catalogTtlMilliseconds
]

{ #category : 'testing' }
PRCRemoteClass >> isMeta [
	"Metaclass names carry the ' class' suffix; class names cannot contain spaces."
	^ self name endsWith: ' class'
]

{ #category : 'testing' }
PRCRemoteClass >> isTestCase [
	"Type inference looks up setUp on test classes only; remote method ASTs are never fetched, so the answer stays uniformly false."
	^ false
]

{ #category : 'private' }
PRCRemoteClass >> loadCatalog [
	"Single-flight: one fetch per facade at a time; concurrent callers wait for it and reuse the same answer."
	| mine wait |
	self ensureCatalogCache.
	mine := false.
	wait := catalogMutex critical: [
		catalog ifNotNil: [ ^ catalog ].
		catalogLoading
			ifTrue: [ catalogWait ]
			ifFalse: [ catalogLoading := true. mine := true. nil ] ].
	mine ifFalse: [
		( catalogWait waitTimeoutMilliseconds: 5000 ).
		^ catalogMutex critical: [ catalog ] ].
	[ self fetchCatalogNow ] ensure: [
		catalogMutex critical: [ catalogLoading := false. catalogWait signal ] ].
	^ catalogMutex critical: [ catalog ]
]

{ #category : 'accessing' }
PRCRemoteClass >> lookupSelector: aSelector [
	"Answer nil on purpose: method parse trees stay in the owning image. Local type inference then skips remote methods instead of pulling an AST across the wire."
	^ nil
]

{ #category : 'accessing' }
PRCRemoteClass >> lookupVar: aString [
	"Opal semantic scopes ask the context class for bindings; keep the answer local."
	^ nil class lookupVar: aString
]

{ #category : 'accessing' }
PRCRemoteClass >> lookupVar: aString value: anObject [
	^ nil class lookupVar: aString value: anObject
]

{ #category : 'accessing' }
PRCRemoteClass >> name [
	"Behavior names are symbols; keep the same contract locally."
	^ self prcRemoteClassName asSymbol
]

{ #category : 'accessing' }
PRCRemoteClass >> package [
	| packageName |
	packageName := self catalog at: 'packageName' ifAbsent: [ '' ].
	^ PRCRemotePackage named: packageName asString
]

{ #category : 'initializing' }
PRCRemoteClass >> prcInitializeOn: aConnection reference: aReference [
	super prcInitializeOn: aConnection reference: aReference.
	self initializeCatalogCache.
	^ self
]

{ #category : 'accessing' }
PRCRemoteClass >> prefetchCompletionData [
	self prcConnection prefetchCatalogFor: self
]

{ #category : 'accessing' }
PRCRemoteClass >> prefetchEnvironmentBindings [
	self prcConnection prefetchEnvironmentBindingsFor: self
]

{ #category : 'printing' }
PRCRemoteClass >> printOn: aStream [
	aStream nextPutAll: self name
]

{ #category : 'printing' }
PRCRemoteClass >> printString [
	^ self name asString
]

{ #category : 'accessing' }
PRCRemoteClass >> refreshCatalog [
	"Force a new fetch now and answer the new catalog."
	self invalidateCatalog.
	^ self loadCatalog
]

{ #category : 'accessing' }
PRCRemoteClass >> selectors [
	^ self catalogSymbolsAt: 'selectors'
]

{ #category : 'accessing' }
PRCRemoteClass >> selectorsDo: aBlock [
	self selectors do: aBlock
]

{ #category : 'accessing' }
PRCRemoteClass >> sharedPools [
	^ ( ( self catalog at: 'sharedPoolNames' ifAbsent: [ #() ] )
		collect: [ :each | Smalltalk at: each asSymbol ifAbsent: [ nil ] ] )
			select: [ :each | each notNil ]
]

{ #category : 'accessing' }
PRCRemoteClass >> superclass [
	| superclassName |
	superclassName := self superclassName.
	superclassName isEmpty ifTrue: [ ^ nil ].
	^ self prcConnection
		remoteClassNamed: superclassName
		ifAbsent: [ self prcConnection invoke: self selector: #superclass arguments: #() ]
]

{ #category : 'accessing' }
PRCRemoteClass >> superclassName [
	^ self catalog at: 'superclassName' ifAbsent: [ '' ]
]

{ #category : 'accessing' }
PRCRemoteClass >> withAllSuperclasses [
	^ self allSuperclasses , ( Array with: self )
]
