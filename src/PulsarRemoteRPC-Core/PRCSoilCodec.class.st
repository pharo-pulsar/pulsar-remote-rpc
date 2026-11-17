"
I encode one PRC wire payload in Soil's standalone object format: a behavior
registry preamble followed by the serialized object cluster. Typed envelopes cross
as real instances, like with the STON codec, and identity and sharing survive the
socket. Peers that do not speak Soil negotiate MessagePack instead; a connection
selects me by announcing 'soil' in its wire codec preferences.
"
Class {
	#name : 'PRCSoilCodec',
	#superclass : 'PRCWireCodec',
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'codec' }
PRCSoilCodec >> decode: aByteArray [
	"Decode Soil standalone bytes into a wire value tree. The frame length
	 bound by PRCFrame already limits the input; validation keeps a
	 materialized graph inside the wire value model before it can reach
	 dispatch."

	| value |
	value := aByteArray soilMaterialize.
	self validateWireValue: value depth: 0.
	^ value
]

{ #category : 'codec' }
PRCSoilCodec >> encode: aWireValueTree [
	"Encode one wire value tree in Soil''s standalone format: a registry
	 preamble followed by the serialized cluster. Validation runs before any
	 byte is written, so a live object graph fails here rather than reaching
	 the socket."

	self validateWireValue: aWireValueTree depth: 0.
	^ aWireValueTree soilSerialize
]
