"
Validates and silently reconstructs one Hermes command as an anonymous direct subclass of PRCRemoteCommand. ShiftAnonymousClassInstaller avoids global, package and superclass registration. Method reconstruction avoids source writes, protocol announcements and global pragma caches, under SystemAnnouncer suspension. Installation-only PRCCommandLiteral adapters rebind self-class, metaclass and method literals without changing Hermes or target globals. A failed installation leaves no published class.
"
Class {
	#name : 'PRCCommandInstaller',
	#superclass : 'HEInstaller',
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'installing' }
PRCCommandInstaller >> build: aDefinition [

	^ Smalltalk anonymousClassInstaller make: [ :builder |
		builder
			superclass: PRCRemoteCommand;
			layoutClass: FixedLayout;
			slotsFromString: aDefinition instanceVariables ]
]

{ #category : 'private' }
PRCCommandInstaller >> commandLiteral: exportedObject named: commandName for: commandClass [
	| replacement behavior literalName |

	exportedObject class == HEGlobalVariable ifTrue: [
		exportedObject value = commandName ifTrue: [
			^ PRCCommandLiteral new
				value: commandClass binding;
				yourself ] ].
	exportedObject class == HEExportedMetaclass ifTrue: [
		exportedObject value = commandName ifTrue: [
			^ PRCCommandLiteral new
				value: commandClass class;
				yourself ] ].
	exportedObject class == HEMethodLiteral ifTrue: [
		literalName := (exportedObject class slotNamed: #className)
			read: exportedObject.
		(literalName = commandName asString or: [
			literalName = (commandName, ' class') ]) ifTrue: [
			behavior := literalName = commandName asString
				ifTrue: [ commandClass ]
				ifFalse: [ commandClass class ].
			^ PRCCommandLiteral new
				value: behavior;
				selector: ((exportedObject class slotNamed: #selector)
					read: exportedObject);
				yourself ] ].
	exportedObject class == Array ifTrue: [
		^ exportedObject collect: [ :each |
			self commandLiteral: each named: commandName for: commandClass ] ].
	(exportedObject isKindOf: HEAbstractExported) ifFalse: [
		^ exportedObject ].
	replacement := exportedObject copy.
	exportedObject class allSlots do: [ :slot |
		slot write: (self commandLiteral: (slot read: exportedObject)
			named: commandName for: commandClass) to: replacement ].
	^ replacement
]

{ #category : 'installing' }
PRCCommandInstaller >> installCommandPackage: aPackage named: aName [

	^ SystemAnnouncer uniqueInstance suspendAllWhile: [
		| definition behavior |
		self validatePackage: aPackage named: aName.
		definition := aPackage classes first.
		behavior := self build: definition.
		self installMethods: definition into: behavior.
		self newUndeclaredVariables ifNotEmpty: [
			self error: 'Command installation created undeclared variables' ].
		behavior propertyAt: #prcInstalledCommand put: true.
		behavior ]
]

{ #category : 'installing' }
PRCCommandInstaller >> installMethods: aDefinition into: aClass [

	aDefinition methods do: [ :each |
		self
			rebuildMethod: (self commandLiteral: each
				named: aDefinition className for: aClass)
			into: aClass ].
	aDefinition classSideMethods do: [ :each |
		self
			rebuildMethod: (self commandLiteral: each
				named: aDefinition className for: aClass)
			into: aClass class ]
]

{ #category : 'installing' }
PRCCommandInstaller >> rebuildMethod: hermesMethod into: aClass [
	"Reconstruct transient methods without protocols, announcements or global caches."
	| newMethod literalSpace extendedEnvironment |

	(self shouldBuildMethod: hermesMethod in: aClass) ifFalse: [
		^ self ].
	extendedEnvironment := HEExtendedEnvironment new
		inner: environment;
		newClass: aClass;
		newSelector: hermesMethod name;
		yourself.
	newMethod := CompiledMethod
		basicNew: hermesMethod bytecode size + CompiledMethod trailerSize
		header: (hermesMethod headerFor: extendedEnvironment).
	extendedEnvironment newMethod: newMethod.
	hermesMethod literals doWithIndex: [ :each :index |
		newMethod literalAt: index put: (each asLiteralIn: extendedEnvironment) ].
	newMethod classBinding: aClass binding.
	literalSpace := (hermesMethod literals size + 1) * Smalltalk wordSize.
	hermesMethod bytecode doWithIndex: [ :each :index |
		newMethod at: index + literalSpace put: each ].
	aClass addSelectorSilently: hermesMethod name withMethod: newMethod
]

{ #category : 'validation' }
PRCCommandInstaller >> validateExported: anObject classes: definitions depth: aDepth [
	| kind name encoderName |

	aDepth > 64 ifTrue: [ self error: 'Command literals are nested too deeply' ].
	(anObject isKindOf: HEAbstractExported) ifTrue: [
		kind := anObject class name.
		(#(HEMethod HECompiledBlock HEConstantBlock PRCHECleanBlock HEAdditionalMethodState HEArray
			HEAssociation HEBoolean HEByteArray HEByteString HECharacter HEClassVariable
			HEExportedMetaclass HEFloat HEFraction HEGlobalVariable HEInteger
			HEMethodLiteral HEPragma HEScaledDecimal HESymbol HEUndefinedObject HEWideString)
				includes: kind) ifFalse: [
					self error: 'Unsupported or executable Hermes literal: ', kind ].
		(#(HEGlobalVariable HEExportedMetaclass) includes: kind) ifTrue: [
			name := anObject value asSymbol.
			((environment includesKey: name) or: [
				definitions anySatisfy: [ :each | each className = name ] ]) ifFalse: [
					self error: 'Missing command dependency: ', name ] ].
		kind = #HEClassVariable ifTrue: [
			self error: 'Command class variable literals are not supported' ].
		kind = #HEMethodLiteral ifTrue: [
			self validateMethodLiteral: anObject classes: definitions ].
		(#(HEMethod HECompiledBlock) includes: kind) ifTrue: [
			encoderName := (anObject class slotNamed: #encoderClassName) read: anObject.
			(environment includesKey: encoderName asSymbol) ifFalse: [
				self error: 'Missing command bytecode encoder: ', encoderName ] ].
		anObject class allSlots do: [ :slot |
			self validateExported: (slot read: anObject)
				classes: definitions depth: aDepth + 1 ].
		^ self ].
	anObject class == Array ifTrue: [
		anObject do: [ :each |
			self validateExported: each classes: definitions depth: aDepth + 1 ] ]
]

{ #category : 'validation' }
PRCCommandInstaller >> validateMethodLiteral: aLiteral classes: definitions [
	| className selector definition isMeta behavior |

	className := (aLiteral class slotNamed: #className) read: aLiteral.
	selector := (aLiteral class slotNamed: #selector) read: aLiteral.
	isMeta := className endsWith: ' class'.
	isMeta ifTrue: [ className := className allButLast: 6 ].
	definition := definitions
		detect: [ :each | each className = className asSymbol ]
		ifNone: [ nil ].
	definition
		ifNotNil: [
			((isMeta ifTrue: [ definition classSideMethods ] ifFalse: [ definition methods ])
				anySatisfy: [ :each | each name = selector ]) ifFalse: [
					self error: 'Missing command method literal: ', className, '>>', selector ] ]
		ifNil: [
			behavior := environment at: className asSymbol ifAbsent: [
				self error: 'Missing command dependency: ', className ].
			isMeta ifTrue: [ behavior := behavior class ].
			(behavior includesSelector: selector) ifFalse: [
				self error: 'Missing command method literal: ', className, '>>', selector ] ]
]

{ #category : 'validation' }
PRCCommandInstaller >> validatePackage: aPackage named: aName [
	| definition |

	(aPackage packageName = 'PulsarRemoteRPC-InstalledCommands' and: [
		aPackage traits isEmpty and: [ aPackage extensionMethods isEmpty ] ])
		ifFalse: [ self error: 'Expected a command-only Hermes package' ].
	aPackage classes size = 1 ifFalse: [
		self error: 'Expected one direct remote command subclass' ].
	definition := aPackage classes first.
	(definition className = aName asSymbol and: [
		definition superclass = #PRCRemoteCommand ])
		ifFalse: [ self error: 'Expected a direct PRCRemoteCommand subclass' ].
	(definition layoutClass = #FixedLayout and: [
		definition classVariables isEmpty and: [
			definition sharedPools isEmpty and: [
				definition classInstancevariables isEmpty ] ] ])
		ifFalse: [ self error: 'Unsupported command layout or shared state' ].
	((definition traitComposition value isEmpty and: [
		definition classTraitComposition value isEmpty ]) and: [
		definition classSideMethods noneSatisfy: [
			:each | each name = #initialize ] ])
		ifFalse: [
			self error: 'Command traits and class initialization are not supported' ].
	definition methods, definition classSideMethods do: [ :each |
		self validateExported: each classes: aPackage classes depth: 0 ]
]
