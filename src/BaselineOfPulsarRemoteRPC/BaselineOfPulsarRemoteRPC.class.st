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
			spec package: 'PulsarRemoteRPC-Core'.
			spec package: 'PulsarRemoteRPC-Server' with: [ spec requires: #( 'PulsarRemoteRPC-Core' ) ].
			spec package: 'PulsarRemoteRPC-Client' with: [ spec requires: #( 'PulsarRemoteRPC-Core' ) ].
			spec
				package: 'PulsarRemoteRPC-Tests'
				with: [ spec requires: #( 'PulsarRemoteRPC-Core' 'PulsarRemoteRPC-Server' 'PulsarRemoteRPC-Client' ) ].
			spec
				group: 'core' with: #( 'PulsarRemoteRPC-Core' );
				group: 'server' with: #( 'PulsarRemoteRPC-Core' 'PulsarRemoteRPC-Server' );
				group: 'client' with: #( 'PulsarRemoteRPC-Core' 'PulsarRemoteRPC-Client' );
				group: 'full' with: #( 'PulsarRemoteRPC-Core' 'PulsarRemoteRPC-Server' 'PulsarRemoteRPC-Client' );
				group: 'tests' with: #( 'PulsarRemoteRPC-Tests' );
				group: 'default' with: #( 'full' ) ]
]
