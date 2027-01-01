"
I am the local stand-in for a class that lives in the peer image.

I answer the class protocol that local tools use as a compile or completion context (compiler, selectors, instance and class variables, shared pools) from a catalog fetched once from the owning image, so completion and styling heuristics can run entirely in this image against the peer class data. My compiler is a local OpalCompiler and variable lookup stays local; nothing that takes a block is forwarded for those paths.

Everything outside that local surface is forwarded to the real class in the owning image, so full class behavior remains available.
Catalog caching and environment mirroring are proxy infrastructure: their selectors are prc-prefixed so they never shadow a message the remote class could implement.
"
Class {
	#name : 'PRCRemoteClass',
	#superclass : 'PRCRemoteObject',
	#instVars : [
		'catalog',
		'catalogFetchedAt',
		'catalogLoading',
		'catalogWait',
		'catalogMutex',
		'catalogGeneration'
	],
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'proxy protocol' }
PRCRemoteClass class >> proxyProtocolSelectors [
	^ super proxyProtocolSelectors , #( #inspectionAllReferences: #inspectionClassDefinition: #bindingOf: #compilerClass #environment #hasBindingOf: #isPool #remoteEnvironmentIncludes: #allInstVarNames #allSuperclasses #class #classSide #classVarNames #compiler #displayString #hasBindingThatBeginsWith: #inheritsFrom: #instVarNames #instanceSide #isBehavior #isMeta #isTestCase #lookupSelector: #lookupVar: #lookupVar:value: #name #package #printOn: #printString #selectors #selectorsDo: #sharedPools #superclass #withAllSuperclasses #systemIconName )
]

{ #category : 'accessing' }
PRCRemoteClass >> allInstVarNames [
	^ self prcCatalogSymbolsAt: 'allInstVarNames'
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

{ #category : 'binding' }
PRCRemoteClass >> bindingOf: aString [
	^ self lookupVar: aString
]

{ #category : 'class membership' }
PRCRemoteClass >> class [
	| facade |

	self isMeta ifTrue: [ ^ Metaclass ].
	^ self prcInspect: [
		facade := (self prcReference metadata
			at: 'anonymousClass' ifAbsent: [ false ])
			ifTrue: [
				self prcConnection invoke: self selector: #class arguments: #() ]
			ifFalse: [
				self prcConnection
					remoteClassNamed: (self name, ' class')
					ifAbsent: [
						self prcConnection invoke: self selector: #class
							arguments: #() ] ].
		self prcConnection prefetchCatalogFor: facade.
		facade
	] ifDisconnected: [ self prcLocalClass ]
]

{ #category : 'accessing' }
PRCRemoteClass >> classSide [
	^ self class
]

{ #category : 'accessing' }
PRCRemoteClass >> classVarNames [
	^ self prcCatalogSymbolsAt: 'classVarNames'
]

{ #category : 'accessing' }
PRCRemoteClass >> compiler [
	"A local compiler retains the owning class for parsing and remote installation."

	^ PRCRemoteCompiler new
		class: self;
		yourself
]

{ #category : 'binding' }
PRCRemoteClass >> compilerClass [
	^ PRCRemoteCompiler
]

{ #category : 'printing' }
PRCRemoteClass >> displayString [
	^ self name asString
]

{ #category : 'binding' }
PRCRemoteClass >> environment [
	^ Smalltalk globals
]

{ #category : 'binding' }
PRCRemoteClass >> hasBindingOf: aString [
	^ ( self lookupVar: aString ) notNil
]

{ #category : 'testing' }
PRCRemoteClass >> hasBindingThatBeginsWith: aString [
	"Mirror Class>>hasBindingThatBeginsWith: locally: slots, own class variables, shared pools (with nested pools) and the owning image environment, in that order."
	| prefix |
	prefix := aString asString.
	( self prcBindingInstanceVariableNames anySatisfy: [ :each | each beginsWith: prefix ] ) ifTrue: [ ^ true ].
	( self prcBindingClassVariableNames anySatisfy: [ :each | each beginsWith: prefix ] ) ifTrue: [ ^ true ].
	( self prcBindingSharedPoolBindingNames anySatisfy: [ :each | each beginsWith: prefix ] ) ifTrue: [ ^ true ].
	^ self prcEnvironmentBindings hasBindingBeginningWith: prefix
]

{ #category : 'testing' }
PRCRemoteClass >> inheritsFrom: aBehavior [
	^ self allSuperclasses includes: aBehavior
]

{ #category : 'inspections' }
PRCRemoteClass >> inspectionAllReferences: aBuilder [
	"References recorded by the peer's SystemNavigation, grouped by class."
	| rows roots treeTable |
	rows := ( self prcReferenceRows asSortedCollection: [ :a :b | ( a second ) <= ( b second ) ] ) asArray.
	roots := ( ( rows collect: [ :each | each first ] ) asSet ) asSortedCollection asArray.
	treeTable := aBuilder newTreeTable.
	treeTable addStyle: 'stList'.
	treeTable roots: roots.
	treeTable children: [ :each |
		each isString
			ifTrue: [ rows select: [ :row | row first = each ] ]
			ifFalse: [ #() ] ].
	treeTable addColumn: ( SpStringTableColumn
		title: 'References'
		evaluated: [ :each |
			each isString
				ifTrue: [ each ]
				ifFalse: [ each second , ' (' , each third , ')' ] ] ).
	^ treeTable
]

{ #category : 'inspections' }
PRCRemoteClass >> inspectionClassDefinition: aBuilder [
	"This provides an editable definition of the remote class"
	^ aBuilder newCode
		addStyle: 'stCode';
		beForObject: self;
		text: self definitionString;
		whenSubmitDo: [ :code | self prcInstallDefinition: code ];
		yourself
]

{ #category : 'accessing' }
PRCRemoteClass >> instVarNames [
	^ self prcCatalogSymbolsAt: 'instVarNames'
]

{ #category : 'accessing' }
PRCRemoteClass >> instanceSide [
	^ self isMeta ifTrue: [ super instanceSide ] ifFalse: [ self ]
]

{ #category : 'testing' }
PRCRemoteClass >> isBehavior [
	^ true
]

{ #category : 'testing' }
PRCRemoteClass >> isMeta [
	"Metaclass names carry the ' class' suffix; class names cannot contain spaces."
	^ self name endsWith: ' class'
]

{ #category : 'binding' }
PRCRemoteClass >> isPool [
	^ false
]

{ #category : 'testing' }
PRCRemoteClass >> isTestCase [
	"Type inference looks up setUp on test classes only; remote method ASTs are never fetched, so the answer stays uniformly false."
	^ false
]

{ #category : 'accessing' }
PRCRemoteClass >> lookupSelector: aSelector [
	"Answer nil on purpose: method parse trees stay in the owning image. Local type inference then skips remote methods instead of pulling an AST across the wire."
	^ nil
]

{ #category : 'binding' }
PRCRemoteClass >> lookupVar: aString [
	"Resolve kind/style locally; bindings fetch peer values and users only on demand."
	| name bindingStyle |

	name := aString asString.
	
	self isMeta ifFalse: [
		(self allInstVarNames anySatisfy: [ :each | each asString = name ])
			ifTrue: [ ^ InstanceVariableSlot new named: name asSymbol ] ].
	
	bindingStyle := nil.
	(self prcBindingClassVariableNames anySatisfy: [ :each | each asString = name ])
		ifTrue: [ bindingStyle := #classVar ].
	
	bindingStyle ifNil: [
		(self prcBindingSharedPoolBindingNames anySatisfy: [ :each | each asString = name ])
			ifTrue: [ bindingStyle := #poolConstant ] ].
	
	bindingStyle ifNil: [
		(self remoteEnvironmentIncludes: name)
			ifTrue: [ bindingStyle := #globalVar ] ].
	
	bindingStyle ifNil: [ ^ nil ].
	
	^ (PRCRemoteVariableBinding key: name asSymbol value: nil style: bindingStyle)
		remoteClass: self;
		yourself
]

{ #category : 'binding' }
PRCRemoteClass >> lookupVar: aString value: anObject [
	"Assignments use the same local binding; the value is not forwarded."
	^ self lookupVar: aString
]

{ #category : 'accessing' }
PRCRemoteClass >> name [
	"Behavior names are symbols; keep the same contract locally."
	^ self prcRemoteClassName asSymbol
]

{ #category : 'accessing' }
PRCRemoteClass >> package [
	| packageName |
	packageName := self prcCatalog at: 'packageName' ifAbsent: [ '' ].
	^ PRCRemotePackage named: packageName asString
]

{ #category : 'accessing' }
PRCRemoteClass >> prcBindingClassVariableNames [
	^ self prcCatalog at: 'bindingClassVariableNames' ifAbsent: [ #() ]
]

{ #category : 'accessing' }
PRCRemoteClass >> prcBindingInstanceVariableNames [
	^ self prcCatalog at: 'bindingInstanceVariableNames' ifAbsent: [ #() ]
]

{ #category : 'accessing' }
PRCRemoteClass >> prcBindingSharedPoolBindingNames [
	| names |
	names := self prcCatalog at: 'bindingSharedPoolBindingNames' ifAbsent: [ '' ].
	names isEmpty ifTrue: [ ^ #() ].
	^ names substrings: ','
]

{ #category : 'accessing' }
PRCRemoteClass >> prcCatalog [
	"Answer the cached class catalog. A catalog older than the connection TTL is served as is, and a background refresh is scheduled so latency stays out of the keystroke path."
	| value |
	self prcEnsureCatalogCache.
	value := catalogMutex critical: [ catalog ].
	value ifNil: [ ^ self prcLoadCatalog ].
	self prcIsCatalogExpired ifTrue: [ self prcConnection prefetchCatalogFor: self ].
	^ value
]

{ #category : 'private' }
PRCRemoteClass >> prcCatalogSymbolsAt: aKey [
	^ ( self prcCatalog at: aKey ifAbsent: [ #() ] ) collect: [ :each | each asSymbol ]
]

{ #category : 'accessing' }
PRCRemoteClass >> prcCatalogTtlMilliseconds [
	^ self prcConnection catalogTtlMilliseconds
]

{ #category : 'private' }
PRCRemoteClass >> prcCatalogWaitMilliseconds [

	^ 5000
]

{ #category : 'private' }
PRCRemoteClass >> prcEmptyCatalog [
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
PRCRemoteClass >> prcEnsureCatalogCache [

	(catalogMutex notNil and: [ catalogGeneration notNil ]) ifTrue: [ ^ self ].
	self prcInitializeCatalogCache
]

{ #category : 'accessing' }
PRCRemoteClass >> prcEnvironmentBindings [
	^ self prcConnection environmentBindingsFor: self
]

{ #category : 'accessing' }
PRCRemoteClass >> prcEnvironmentKey [
	^ self prcCatalog at: 'environmentKey' ifAbsent: [ '' ]
]

{ #category : 'private' }
PRCRemoteClass >> prcFetchCatalogNow [
	"Fetch without publishing: the owning generation decides whether this result is current."

	^ [ self prcConnection
		call: 'Class.catalog'
		with: (Dictionary newFrom: { 'receiver' -> self prcReference })
		timeoutMilliseconds: 3000 ]
		on: Error
		do: [ :e | self prcEmptyCatalog ]
]

{ #category : 'private' }
PRCRemoteClass >> prcFinishCatalogGeneration: generationInteger value: catalogValue [
	"An obsolete loader cannot publish or wake a newer generation."
	| waiters result |

	result := catalogValue ifNil: [ self prcEmptyCatalog ].
	waiters := catalogMutex critical: [
		| previous |
		catalogGeneration = generationInteger ifFalse: [ ^ self ].
		catalog := result.
		catalogFetchedAt := Time millisecondClockValue.
		catalogLoading := false.
		previous := catalogWait.
		catalogWait := OrderedCollection new.
		previous ].
	waiters do: [ :each | each completeWith: result ]
]

{ #category : 'testing' }
PRCRemoteClass >> prcHasCatalog [
	self prcEnsureCatalogCache.
	^ catalogMutex critical: [ catalog notNil ]
]

{ #category : 'initializing' }
PRCRemoteClass >> prcInitializeCatalogCache [

	catalogWait := OrderedCollection new.
	catalogLoading := false.
	catalogGeneration := 0.
	catalogMutex := Mutex new
]

{ #category : 'initializing' }
PRCRemoteClass >> prcInitializeOn: aConnection reference: aReference [
	super prcInitializeOn: aConnection reference: aReference.
	self prcInitializeCatalogCache.
	^ self
]

{ #category : 'inspections' }
PRCRemoteClass >> prcInstallDefinition: aString [
	"Install this definition on the peer; the evaluator compiles it in the owning image."
	| compiler |
	compiler := PRCRemoteCompiler new.
	compiler receiver: self.
	compiler source: aString.
	compiler evaluate.
	self prcRefreshCatalog.
	^ self
]

{ #category : 'accessing' }
PRCRemoteClass >> prcInvalidateCatalog [
	| waiters |

	self prcEnsureCatalogCache.
	waiters := catalogMutex critical: [
		| previous |
		catalog := nil.
		catalogFetchedAt := nil.
		catalogGeneration := catalogGeneration + 1.
		catalogLoading := false.
		previous := catalogWait.
		catalogWait := OrderedCollection new.
		previous ].
	waiters do: [ :each | each completeWith: nil ]
]

{ #category : 'testing' }
PRCRemoteClass >> prcIsCatalogExpired [

	catalogFetchedAt ifNil: [ ^ true ].
	^ (Time millisecondsSince: catalogFetchedAt) > self prcCatalogTtlMilliseconds
]

{ #category : 'private' }
PRCRemoteClass >> prcLoadCatalog [
	"One loader per generation; each follower owns a separate completion semaphore."
	| result mine generation waiter |

	self prcEnsureCatalogCache.
	result := nil.
	[ result isNil ] whileTrue: [
		mine := false.
		waiter := nil.
		generation := catalogMutex critical: [
			catalog ifNotNil: [ ^ catalog ].
			catalogLoading
				ifTrue: [
					waiter := PRCPendingCall new.
					catalogWait add: waiter ]
				ifFalse: [
					catalogLoading := true.
					mine := true ].
			catalogGeneration ].
		result := mine
			ifTrue: [ self prcLoadCatalogGeneration: generation ]
			ifFalse: [ self prcWaitForCatalog: waiter ] ].
	^ result
]

{ #category : 'private' }
PRCRemoteClass >> prcLoadCatalogGeneration: aGeneration [
	| result |

	[ result := self prcFetchCatalogNow ] ensure: [
		self prcFinishCatalogGeneration: aGeneration value: result ].
	^ catalogMutex critical: [
		catalogGeneration = aGeneration
			ifTrue: [ catalog ]
			ifFalse: [ nil ] ]
]

{ #category : 'accessing' }
PRCRemoteClass >> prcPrefetchCompletionData [
	self prcConnection prefetchCatalogFor: self
]

{ #category : 'accessing' }
PRCRemoteClass >> prcPrefetchEnvironmentBindings [
	self prcConnection prefetchEnvironmentBindingsFor: self
]

{ #category : 'inspections' }
PRCRemoteClass >> prcReferenceRows [
	"Answer class/selector/side rows from the peer's SystemNavigation in one round trip."
	| answer text rows |
	answer := self prcConnection
		remoteEvaluate: 'String streamContents: [ :out |
	( SystemNavigation default allReferencesTo: self binding ) do: [ :each |
		out
			nextPutAll: each methodClass name asString;
			nextPut: Character tab;
			nextPutAll: each selector asString;
			nextPut: Character tab;
			nextPutAll: each methodClass isMeta printString;
			cr ] ]'
		on: self.
	( answer first = 'ok' and: [ answer second isString ] ) ifFalse: [ ^ #() ].
	text := answer second.
	rows := OrderedCollection new.
	( text lines reject: [ :each | each isEmpty ] ) do: [ :each |
		| parts |
		parts := each substrings: ( String with: Character tab ).
		( parts size >= 3 ) ifTrue: [
			rows add: ( Array
				with: ( parts at: 1 )
				with: ( parts at: 2 )
				with: ( ( parts at: 3 ) = 'true' ifTrue: [ 'class' ] ifFalse: [ 'instance' ] ) ) ] ].
	^ rows asArray
]

{ #category : 'accessing' }
PRCRemoteClass >> prcRefreshCatalog [
	"Force a new fetch now and answer the new catalog."
	self prcInvalidateCatalog.
	^ self prcLoadCatalog
]

{ #category : 'accessing' }
PRCRemoteClass >> prcSuperclassName [
	^ self prcCatalog at: 'superclassName' ifAbsent: [ '' ]
]

{ #category : 'private' }
PRCRemoteClass >> prcWaitForCatalog: aWaiter [

	^ [
		[ aWaiter
			waitForMilliseconds: self prcCatalogWaitMilliseconds
			on: self prcConnection timeoutScheduler ]
			on: Error
			do: [ :e | self prcEmptyCatalog ] ] ensure: [
		catalogMutex critical: [ catalogWait remove: aWaiter ifAbsent: [ ] ] ]
]

{ #category : 'printing' }
PRCRemoteClass >> printOn: aStream [
	aStream nextPutAll: self name
]

{ #category : 'printing' }
PRCRemoteClass >> printString [
	^ self name asString
]

{ #category : 'binding' }
PRCRemoteClass >> remoteEnvironmentIncludes: aString [

	^ self prcEnvironmentBindings names
		anySatisfy: [ :each | each asString = aString asString ]
]

{ #category : 'accessing' }
PRCRemoteClass >> selectors [
	^ self prcCatalogSymbolsAt: 'selectors'
]

{ #category : 'accessing' }
PRCRemoteClass >> selectorsDo: aBlock [
	self selectors do: aBlock
]

{ #category : 'accessing' }
PRCRemoteClass >> sharedPools [
	^ ( ( self prcCatalog at: 'sharedPoolNames' ifAbsent: [ #() ] )
		collect: [ :each | Smalltalk at: each asSymbol ifAbsent: [ nil ] ] )
			select: [ :each | each notNil ]
]

{ #category : 'accessing' }
PRCRemoteClass >> superclass [
	| superclassName |

	^ self prcInspect: [
		superclassName := self prcSuperclassName.
		superclassName isEmpty
			ifTrue: [ nil ]
			ifFalse: [
				self prcConnection
					remoteClassNamed: superclassName
					ifAbsent: [ self prcConnection invoke: self selector: #superclass arguments: #() ] ]
	] ifDisconnected: [ nil ]
]

{ #category : 'accessing' }
PRCRemoteClass >> withAllSuperclasses [
	^ self allSuperclasses , ( Array with: self )
]
