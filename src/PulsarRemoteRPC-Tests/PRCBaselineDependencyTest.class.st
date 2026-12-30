"
Checks the effective top-level Metacello dependency graph without loading projects or contacting repositories. Server images use built-in Hermes; only client loads request Hermes-Exporter.
"
Class {
	#name : 'PRCBaselineDependencyTest',
	#superclass : 'TestCase',
	#category : 'PulsarRemoteRPC-Tests',
	#package : 'PulsarRemoteRPC-Tests'
}

{ #category : 'helpers' }
PRCBaselineDependencyTest >> dependenciesOf: aName [
	| version pending visited |

	version := self version.
	pending := OrderedCollection with: aName.
	visited := Set new.
	[ pending isEmpty ] whileFalse: [
		| name entry |
		name := pending removeFirst.
		(visited includes: name) ifFalse: [
			visited add: name.
			entry := version packageNamed: name.
			self assert: entry isNotNil description: 'Unresolved dependency: ', name.
			entry isGroupSpec
				ifTrue: [ pending addAll: entry includes ]
				ifFalse: [
					entry isPackageSpec ifTrue: [
						pending addAll: entry requires.
						pending addAll: entry includes ] ] ] ].
	^ visited
]

{ #category : 'tests' }
PRCBaselineDependencyTest >> testAllGroupsResolve [

	#('server' 'client' 'tests' 'full' 'default') do: [ :name |
		self assert: (self dependenciesOf: name) isNotEmpty ]
]

{ #category : 'tests' }
PRCBaselineDependencyTest >> testClientStillLoadsExporter [
	| exporter |

	self assert: ((self dependenciesOf: 'client') includes: 'HermesExporter').
	exporter := (self version packageNamed: 'HermesExporter') projectReference.
	self assert: exporter className equals: 'BaselineOfHermes'.
	self assert: exporter loads equals: #('Hermes-Exporter')
]

{ #category : 'tests' }
PRCBaselineDependencyTest >> testCoreDoesNotFetchHermes [

	self assert: (self version packageNamed: 'PulsarRemoteRPC-Core') requires
		equals: #('Soil')
]

{ #category : 'tests' }
PRCBaselineDependencyTest >> testNoUpstreamHermesCoreProjectDeclared [

	self assert: (self version packageNamed: 'Hermes') isNil
]

{ #category : 'tests' }
PRCBaselineDependencyTest >> testServerDoesNotFetchHermes [

	self assert: (self dependenciesOf: 'server')
		equals: #('server' 'Soil' 'PulsarRemoteRPC-Core' 'PulsarRemoteRPC-Server') asSet
]

{ #category : 'helpers' }
PRCBaselineDependencyTest >> version [

	^ BaselineOfPulsarRemoteRPC project version
]
