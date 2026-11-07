"
A small target class whose methods can be compiled, changed, and removed by the method editing integration tests. The fixture supplies a stable selector without modifying production code.
"
Class {
	#name : 'PRCEditFixture',
	#superclass : 'Object',
	#category : 'PulsarRemoteRPC-Tests',
	#package : 'PulsarRemoteRPC-Tests'
}

{ #category : 'examples' }
PRCEditFixture class >> answer [
	^ 2
]

{ #category : 'examples' }
PRCEditFixture >> value [
	^ 1
]
