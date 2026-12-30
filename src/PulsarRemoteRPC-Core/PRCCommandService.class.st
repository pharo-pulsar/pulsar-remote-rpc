"
Provides RPC lookup and one-time Hermes installation of portable command classes. Installed classes belong to the target image, while their proxies belong to each connection.
"
Class {
	#name : 'PRCCommandService',
	#superclass : 'Object',
	#classVars : [
		'InstallationLock'
	],
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'execution' }
PRCCommandService class >> execute: parameters in: session [
	| target arguments command |

	target := parameters at: 'receiver'.
	arguments := parameters at: 'arguments'.
	(target isClass and: [ target inheritsFrom: PRCRemoteCommand ]) ifFalse: [
		PRCInvalidTargetError signal: 'Expected a target command class' ].
	arguments isArray ifFalse: [
		PRCInvalidParametersError signal: 'Command arguments must be an Array' ].
	command := target new.
	command populateWith: (arguments collect: [ :each | session objectFor: each ]).
	^ PRCObjectService resultFor: command execute in: session
]

{ #category : 'initialization' }
PRCCommandService class >> initialize [

	InstallationLock := Mutex new
]

{ #category : 'installing' }
PRCCommandService class >> install: parameters [
	| name bytes package reader candidate |

	name := parameters at: 'name'.
	bytes := parameters at: 'bytes'.
	(name isString and: [ bytes class == ByteArray and: [ bytes size <= 250000 ] ])
		ifFalse: [ PRCInvalidParametersError signal: 'Invalid Hermes command payload' ].
	(parameters at: 'wordSize') = Smalltalk wordSize ifFalse: [
		self error: 'Incompatible command word size' ].
	(parameters at: 'pharoMajor') = SystemVersion current major ifFalse: [
		self error: 'Incompatible command Pharo version' ].
	(parameters at: 'baseSlots') = PRCRemoteCommand allInstVarNames asArray ifFalse: [
		self error: 'Incompatible remote command base layout' ].
	^ InstallationLock critical: [
		candidate := Smalltalk globals at: name asSymbol ifAbsent: [ nil ].
		candidate
			ifNotNil: [
				(candidate isClass and: [
					(candidate propertyAt: #prcCommandBytes ifAbsent: [ nil ]) = bytes ])
					ifFalse: [ self error: 'Command class name is already in use: ', name ].
				candidate ]
			ifNil: [
				reader := HEBinaryReader new stream: bytes readStream.
				package := HEPackage readFrom: reader.
				reader stream atEnd ifFalse: [
					self error: 'Trailing data in Hermes command payload' ].
				PRCCommandInstaller new installCommandPackage: package named: name.
				candidate := Smalltalk globals at: name asSymbol.
				candidate propertyAt: #prcCommandBytes put: bytes.
				candidate ] ]
]

{ #category : 'registration' }
PRCCommandService class >> installOn: aDispatcher [

	aDispatcher
		register: 'Command.lookup'
		withSessionDo: [ :parameters :session |
			PRCObjectService resultFor: (self lookup: (parameters at: 'name')) in: session ].
	aDispatcher
		register: 'Command.install'
		withSessionDo: [ :parameters :session |
			PRCObjectService resultFor: (self install: parameters) in: session ].
	aDispatcher
		register: 'Command.execute'
		withSessionDo: [ :parameters :session | self execute: parameters in: session ]
]

{ #category : 'accessing' }
PRCCommandService class >> lookup: aName [
	| candidate |

	(aName isString and: [ aName isNotEmpty ]) ifFalse: [
		PRCInvalidParametersError signal: 'Expected a command class name' ].
	^ InstallationLock critical: [
		candidate := Smalltalk globals at: aName asSymbol ifAbsent: [ nil ].
		candidate ifNotNil: [
			((candidate isClass and: [ candidate inheritsFrom: PRCRemoteCommand ]) and: [
				candidate propertyAt: #prcInstalledCommand ifAbsent: [ false ] ])
				ifFalse: [ self error: 'Command class name is already in use: ', aName ] ].
		candidate ]
]
