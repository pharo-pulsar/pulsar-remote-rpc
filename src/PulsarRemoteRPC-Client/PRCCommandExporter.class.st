"
Exports a remote command subclass and its command-only superclass chain as a Hermes binary package. It does not export arbitrary dependencies or command instance state.
"
Class {
	#name : 'PRCCommandExporter',
	#superclass : 'Object',
	#category : 'PulsarRemoteRPC-Client',
	#package : 'PulsarRemoteRPC-Client'
}

{ #category : 'exporting' }
PRCCommandExporter class >> export: aClass [
	| package current hierarchy stream writer |

	(aClass inheritsFrom: PRCRemoteCommand) ifFalse: [
		self error: 'Only PRCRemoteCommand subclasses can be transmitted' ].
	(HEClass respondsTo: #for:) ifFalse: [
		self error: 'Remote command export requires Hermes-Exporter' ].
	hierarchy := OrderedCollection new.
	current := aClass.
	[ current == PRCRemoteCommand ] whileFalse: [
		current classPool ifNotEmpty: [
			self error: 'Portable commands must not depend on class variable state' ].
		current sharedPools ifNotEmpty: [
			self error: 'Portable commands must not use shared pools' ].
		(current traitComposition isEmpty and: [ current class traitComposition isEmpty ])
			ifFalse: [ self error: 'Portable command traits are not supported' ].
		hierarchy addFirst: current.
		current := current superclass ].
	package := HEPackage new.
	package packageName: 'PulsarRemoteRPC-InstalledCommands'.
	hierarchy do: [ :each | package addClass: (self exportedClass: each) ].
	stream := WriteStream on: ByteArray new.
	writer := HEBinaryReaderWriter new stream: stream.
	package writeInto: writer.
	^ stream contents
]

{ #category : 'exporting' }
PRCCommandExporter class >> exportedClass: aClass [
	| exported |

	exported := HEClass new.
	exported
		className: aClass name;
		superclass: aClass superclass name;
		instanceVariables: ((aClass slots collect: #name) joinUsing: ' ');
		classInstancevariables: ((aClass class slots collect: #name) joinUsing: ' ');
		classVariables: (aClass classPool keys joinUsing: ' ');
		sharedPools: ((aClass sharedPools collect: #name) joinUsing: ' ');
		layoutClass: aClass classLayout class name;
		packageName: 'PulsarRemoteRPC-InstalledCommands';
		tagName: '';
		traitComposition: #() asExportedLiteral;
		classTraitComposition: #() asExportedLiteral;
		methods: ((aClass localMethods reject: #isExtension) collect: [ :each | HEMethod for: each ]);
		classSideMethods: ((aClass class localMethods reject: #isExtension) collect: [ :each | HEMethod for: each ]).
	^ exported
]
