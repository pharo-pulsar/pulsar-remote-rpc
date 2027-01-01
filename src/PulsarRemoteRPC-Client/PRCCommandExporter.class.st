"
Exports one direct PRCRemoteCommand subclass as a Hermes binary package. It does not export command hierarchies, arbitrary dependencies or command instance state. The exported class name is the connection registry key, not a binding to install in the target's global environment.
"
Class {
	#name : 'PRCCommandExporter',
	#superclass : 'Object',
	#category : 'PulsarRemoteRPC-Client',
	#package : 'PulsarRemoteRPC-Client'
}

{ #category : 'exporting' }
PRCCommandExporter class >> export: aClass [
	| package stream writer |

	aClass superclass == PRCRemoteCommand ifFalse: [
		self error: 'Only direct PRCRemoteCommand subclasses can be transmitted' ].
	(HEClass respondsTo: #for:) ifFalse: [
		self error: 'Remote command export requires Hermes-Exporter' ].
	aClass classPool ifNotEmpty: [
		self error: 'Portable commands must not depend on class variable state' ].
	aClass sharedPools ifNotEmpty: [
		self error: 'Portable commands must not use shared pools' ].
	(aClass traitComposition isEmpty and: [
		aClass class traitComposition isEmpty ])
		ifFalse: [ self error: 'Portable command traits are not supported' ].
	package := HEPackage new.
	package packageName: 'PulsarRemoteRPC-InstalledCommands'.
	package addClass: (self exportedClass: aClass).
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
