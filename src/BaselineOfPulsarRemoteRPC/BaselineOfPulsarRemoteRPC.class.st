"
Metacello baseline. Packages: PulsarRemoteRPC-Core (transport and generic object protocol, loadable even in minimal images), PulsarRemoteRPC-Server (code catalog, test and debug services) and PulsarRemoteRPC-Client (inspection presenters). Groups: core, server, client, full, tests. Default is full.
"
Class {
	#name : 'BaselineOfPulsarRemoteRPC',
	#superclass : 'BaselineOf',
	#category : 'BaselineOfPulsarRemoteRPC',
	#package : 'BaselineOfPulsarRemoteRPC'
}

{ #category : 'baseline' }
BaselineOfPulsarRemoteRPC >> baseline: spec [
	<baseline>
	
	spec for: #common do: [

		self soil: spec.
		self hermesExporter: spec.

		spec package: 'PulsarRemoteRPC-Core' with: [ spec requires: #( 'Soil' ) ].
		spec package: 'PulsarRemoteRPC-Server' with: [ spec requires: #( 'PulsarRemoteRPC-Core' ) ].
		spec package: 'PulsarRemoteRPC-Client' with: [ spec requires: #( 'PulsarRemoteRPC-Core' 'HermesExporter' ) ].
		spec
			package: 'PulsarRemoteRPC-Tests'
			with: [ spec requires: #( 'PulsarRemoteRPC-Core' 'PulsarRemoteRPC-Server' 'PulsarRemoteRPC-Client' ) ].
		spec
			group: 'server' 	with: #( 'PulsarRemoteRPC-Core' 'PulsarRemoteRPC-Server' );
			group: 'client' 	with: #( 'PulsarRemoteRPC-Core' 'PulsarRemoteRPC-Client' );
			group: 'tests' 		with: #( 'server' 'client' 'PulsarRemoteRPC-Tests' );
			group: 'full' 		with: #( 'server' 'client'  'tests');
			group: 'default' 	with: #( 'full' ) ]
]

{ #category : 'external projects' }
BaselineOfPulsarRemoteRPC >> hermesExporter: spec [

	spec baseline: 'HermesExporter' with: [
		spec
			className: 'BaselineOfHermes';
			repository: 'github://pharo-project/hermes:v3.1.3/src';
			loads: #('Hermes-Exporter') ]
]

{ #category : 'external projects' }
BaselineOfPulsarRemoteRPC >> soil: spec [

	spec baseline: 'Soil' with: [
		spec 
			repository: 'github://ApptiveGrid/Soil:v6/src';
			loads: 'Soil-Serializer' ]
]
