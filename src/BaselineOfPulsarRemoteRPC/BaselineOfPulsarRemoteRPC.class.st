Class {
	#name : #BaselineOfPulsarRemoteRPC,
	#superclass : #BaselineOf,
	#category : #BaselineOfPulsarRemoteRPC,
	#package : #BaselineOfPulsarRemoteRPC
}

{ #category : #baseline }
BaselineOfPulsarRemoteRPC >> baseline: spec [
	<baseline>
	spec for: #common do: [
		spec package: 'PulsarRemoteRPC'; package: 'PulsarRemoteRPC-Tests' with: [ spec requires: #( 'PulsarRemoteRPC' ) ].
		spec group: 'default' with: #( 'PulsarRemoteRPC' ); group: 'tests' with: #( 'PulsarRemoteRPC-Tests' ) ]
]
