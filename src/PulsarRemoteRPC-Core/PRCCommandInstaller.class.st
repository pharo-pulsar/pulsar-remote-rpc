"
Validates and installs Hermes command classes without class-side initialization or changes to existing classes. Dependencies are checked before installation; newly created classes are removed if installation fails.
"
Class {
	#name : 'PRCCommandInstaller',
	#superclass : 'HEInstaller',
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'installing' }
PRCCommandInstaller >> installCommandPackage: aPackage named: aName [
	| created |

	self validatePackage: aPackage named: aName.
	created := OrderedCollection new.
	[
		aPackage classes do: [ :each |
			(environment includesKey: each className) ifFalse: [
				created add: (self build: each) ] ].
		created do: [ :behavior |
			| definition |
			definition := aPackage classes detect: [ :each | each className = behavior name ].
			self installMethods: definition into: behavior.
			behavior propertyAt: #prcCommandDefinition put: definition ].
		self newUndeclaredVariables ifNotEmpty: [
			self error: 'Command installation created undeclared variables' ].
		created do: [ :each | each propertyAt: #prcInstalledCommand put: true ]
	] on: Error do: [ :e |
		created reverseDo: [ :each | each removeFromSystem ].
		e pass ].
	^ environment at: aName asSymbol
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
	| definitions names availableNames |

	(aPackage packageName = 'PulsarRemoteRPC-InstalledCommands' and: [
		aPackage traits isEmpty and: [ aPackage extensionMethods isEmpty ] ])
		ifFalse: [ self error: 'Expected a command-only Hermes package' ].
	definitions := aPackage classes.
	(definitions isNotEmpty and: [ definitions size <= 32 ]) ifFalse: [
		self error: 'Invalid command class count' ].
	names := definitions collect: #className.
	(names asSet size = names size and: [ names last = aName asSymbol ]) ifFalse: [
		self error: 'Invalid command class hierarchy' ].
	availableNames := Set with: #PRCRemoteCommand.
	definitions do: [ :each |
		(environment at: each className ifAbsent: [ nil ]) ifNotNil: [ :existing |
			(existing isClass and: [
				(existing propertyAt: #prcInstalledCommand ifAbsent: [ false ]) and: [
					(existing propertyAt: #prcCommandDefinition ifAbsent: [ nil ]) = each ] ])
				ifFalse: [ self error: 'Command class name is already in use: ', each className ] ].
		(availableNames includes: each superclass) ifFalse: [
			self error: 'Command superclass must be an earlier command class' ].
		(each layoutClass = #FixedLayout and: [
			each classVariables isEmpty and: [
			each sharedPools isEmpty and: [ each classInstancevariables isEmpty ] ] ])
			ifFalse: [ self error: 'Unsupported command layout or shared state' ].
		((each traitComposition value isEmpty and: [ each classTraitComposition value isEmpty ]) and: [
			each classSideMethods noneSatisfy: [ :method | method name = #initialize ] ])
			ifFalse: [ self error: 'Command traits and class initialization are not supported' ].
		availableNames add: each className.
		each methods, each classSideMethods do: [ :method |
			self validateExported: method classes: definitions depth: 0 ] ]
]
