"
I am the local stand-in for a class that lives in the peer image.

I answer the class protocol that local tools use as a compile or completion context (compiler, selectors, instance and class variables, shared pools) from a catalog fetched once from the owning image, so completion and styling heuristics can run entirely in this image against the peer class data. My compiler is a local OpalCompiler and variable lookup stays local; nothing that takes a block is forwarded for those paths.

Everything outside that local surface is forwarded to the real class in the owning image, so full class behavior remains available.
"
Class {
	#name : 'PRCRemoteClass',
	#superclass : 'PRCRemoteObject',
	#instVars : [
		'catalog'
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

{ #category : 'private' }
PRCRemoteClass >> catalog [
	"Fetch the plain catalog once per class and connection lifetime. Catalog results are copied values, never references."
	^ catalog ifNil: [ catalog := self prcConnection call: 'Class.catalog'
		with: ( Dictionary newFrom: { 'receiver' -> self prcReference } )
		timeoutMilliseconds: 3000 ]
]

{ #category : 'private' }
PRCRemoteClass >> catalogSymbolsAt: aKey [
	^ ( self catalog at: aKey ifAbsent: [ #() ] ) collect: [ :each | each asSymbol ]
]

{ #category : 'accessing' }
PRCRemoteClass >> class [
	"Answer the metaclass facade; a metaclass facade answers the local Metaclass."
	^ self isMeta
		ifTrue: [ Metaclass ]
		ifFalse: [ self prcConnection
			remoteClassNamed: ( self name , ' class' )
			ifAbsent: [ self prcConnection invoke: self selector: #class arguments: #() ] ]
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
	^ OpalCompiler new
]

{ #category : 'printing' }
PRCRemoteClass >> displayString [
	^ self name asString
]

{ #category : 'testing' }
PRCRemoteClass >> inheritsFrom: aBehavior [
	^ self allSuperclasses includes: aBehavior
]

{ #category : 'accessing' }
PRCRemoteClass >> instVarNames [
	^ self catalogSymbolsAt: 'instVarNames'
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

{ #category : 'printing' }
PRCRemoteClass >> printOn: aStream [
	aStream nextPutAll: self name
]

{ #category : 'printing' }
PRCRemoteClass >> printString [
	^ self name asString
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
