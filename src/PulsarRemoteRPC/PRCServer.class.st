"Loopback-only listener for the first local Pharo-to-Pharo milestone."
Class {
	#name : #PRCServer,
	#superclass : #Object,
	#instVars : [ 'socket', 'dispatcher', 'sessions', 'lock', 'process', 'running' ],
	#category : #'PulsarRemoteRPC-Session',
	#package : #PulsarRemoteRPC
}

{ #category : #initialization }
PRCServer >> initialize [
	super initialize.
	dispatcher := PRCDispatcher new.
	sessions := OrderedCollection new.
	lock := Mutex new.
	running := false
]

{ #category : #accessing }
PRCServer >> dispatcher [
	^ dispatcher
]

{ #category : #accessing }
PRCServer >> port [
	^ socket localPort
]

{ #category : #accessing }
PRCServer >> sessions [
	^ lock critical: [ sessions copy ]
]

{ #category : #lifecycle }
PRCServer >> startOnPort: port [
	socket := Socket newTCP: SocketAddressInformation addressFamilyINET4.
	socket listenOn: port backlogSize: 16 interface: (NetNameResolver addressForName: '127.0.0.1').
	running := true.
	process := [ self acceptLoop ] forkAt: Processor userBackgroundPriority.
	^ self
]

{ #category : #lifecycle }
PRCServer >> acceptLoop [
	[ [ running ] whileTrue: [
		| accepted |
		accepted := socket waitForAcceptFor: 1.
		accepted ifNotNil: [
			[ | session |
				session := PRCConnection onSocket: accepted dispatcher: dispatcher.
				session onClose: [ lock critical: [ sessions remove: session ifAbsent: [ ] ] ].
				lock critical: [ sessions add: session ].
				[ session start ] on: Error do: [ :error |
					lock critical: [ sessions remove: session ifAbsent: [ ] ].
					accepted destroy ] ] forkAt: Processor userBackgroundPriority ] ] ]
		on: Error do: [ :ignored | running ifTrue: [ running := false ] ]
]

{ #category : #lifecycle }
PRCServer >> stop [
	running := false.
	socket ifNotNil: [ socket destroy ].
	self sessions do: [ :session | session close ]
]
