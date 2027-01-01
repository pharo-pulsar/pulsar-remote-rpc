"
Routes command lookup, installation and execution through the arriving RPC connection. Each connection owns its anonymous command classes and installation lock; no global installed-command registry is used. Payload compatibility and definition identity are checked before publication, and execution accepts only a class owned by the arriving session.
"
Class {
	#name : 'PRCCommandService',
	#superclass : 'Object',
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'execution' }
PRCCommandService class >> execute: parameters in: session [
	| target arguments command |

	target := parameters at: 'receiver'.
	arguments := parameters at: 'arguments'.
	(target isClass and: [
		target superclass == PRCRemoteCommand and: [
			session ownsCommandClass: target ] ])
		ifFalse: [
			PRCInvalidTargetError signal: 'Expected a session-owned command class' ].
	arguments isArray ifFalse: [
		PRCInvalidParametersError signal: 'Command arguments must be an Array' ].
	command := target new.
	command populateWith: (arguments collect: [
		:each | session objectFor: each ]).
	^ PRCObjectService resultFor: command execute in: session
]

{ #category : 'installing' }
PRCCommandService class >> install: parameters in: session [
	| name bytes |

	name := parameters at: 'name'.
	bytes := parameters at: 'bytes'.
	(name isString and: [
		name isNotEmpty and: [
			bytes class == ByteArray and: [ bytes size <= 250000 ] ] ])
		ifFalse: [
			PRCInvalidParametersError signal: 'Invalid Hermes command payload' ].
	(parameters at: 'wordSize') = Smalltalk wordSize ifFalse: [
		self error: 'Incompatible command word size' ].
	(parameters at: 'pharoMajor') = SystemVersion current major ifFalse: [
		self error: 'Incompatible command Pharo version' ].
	(parameters at: 'baseSlots') = PRCRemoteCommand allInstVarNames asArray
		ifFalse: [ self error: 'Incompatible remote command base layout' ].
	^ session installCommandNamed: name bytes: bytes using: [
		| reader package |
		reader := HEBinaryReader new stream: bytes readStream.
		package := HEPackage readFrom: reader.
		reader stream atEnd ifFalse: [
			self error: 'Trailing data in Hermes command payload' ].
		PRCCommandInstaller new
			installCommandPackage: package named: name ]
]

{ #category : 'registration' }
PRCCommandService class >> installOn: aDispatcher [

	aDispatcher
		register: 'Command.lookup'
		withSessionDo: [ :parameters :session |
			PRCObjectService
				resultFor: (self lookup: (parameters at: 'name') in: session)
				in: session ].
	aDispatcher
		register: 'Command.install'
		withSessionDo: [ :parameters :session |
			PRCObjectService
				resultFor: (self install: parameters in: session)
				in: session ].
	aDispatcher
		register: 'Command.execute'
		withSessionDo: [ :parameters :session |
			self execute: parameters in: session ]
]

{ #category : 'accessing' }
PRCCommandService class >> lookup: aName in: aSession [

	(aName isString and: [ aName isNotEmpty ]) ifFalse: [
		PRCInvalidParametersError signal: 'Expected a command class name' ].
	^ aSession commandClassNamed: aName
]
