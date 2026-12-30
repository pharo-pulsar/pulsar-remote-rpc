"
A test-only installer that fails during method installation to verify rollback of newly created command classes.
"
Class {
	#name : 'PRCFailingCommandInstaller',
	#superclass : 'PRCCommandInstaller',
	#category : 'PulsarRemoteRPC-Tests',
	#package : 'PulsarRemoteRPC-Tests'
}

{ #category : 'testing' }
PRCFailingCommandInstaller >> installMethods: aDefinition into: aClass [

	self error: 'Injected command installation failure'
]
