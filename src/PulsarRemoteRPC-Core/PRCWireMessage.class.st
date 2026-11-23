"
I am the abstract typed RPC envelope. Subclasses replace the legacy '$prc'-tagged wire maps: STON frames carry these instances directly, and PRCMessagePackCodec converts them with asWireMap/fromWireMap: for legacy peers. Payload slots hold encoded wire value trees produced by PRCReferenceCodec.
"
Class {
	#name : 'PRCWireMessage',
	#superclass : 'PRCWireObject',
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'accessing' }
PRCWireMessage class >> messageFromWireMap: aDictionary [
	"Rebuild the typed envelope from a legacy MessagePack wire map. Field
	 validation that the old processMessage: did by hand now lives in the
	 per-class fromWireMap: and in validateForDispatch."

	| kind |
	kind := aDictionary at: 't' ifAbsent: [ PRCMessageError signal: 'Missing RPC message type' ].
	kind = 0 ifTrue: [ ^ PRCRequestMessage fromWireMap: aDictionary ].
	kind = 2 ifTrue: [ ^ PRCNotificationMessage fromWireMap: aDictionary ].
	kind = 1 ifTrue: [
			(aDictionary at: 'ok' ifAbsent: [ false ])
				ifTrue: [ ^ PRCResultMessage fromWireMap: aDictionary ]
				ifFalse: [ ^ PRCFailureMessage fromWireMap: aDictionary ] ].
	kind = 3 ifTrue: [ ^ PRCCancelMessage fromWireMap: aDictionary ].
	PRCMessageError signal: 'Invalid RPC message type'
]

{ #category : 'accessing' }
PRCWireMessage >> asWireMap [
	"Answer the legacy MessagePack wire map for this envelope."

	^ self subclassResponsibility
]

{ #category : 'encoding' }
PRCWireMessage >> encodeWirePayloadsWith: aBlock [
	"Replace each payload slot holding wire content with aBlock's answer.
	 Messages are built fresh per send under the send lock, so replacing in
	 place is safe. Slots that carry no wire content stay untouched."

	^ self
]

{ #category : 'wire' }
PRCWireMessage >> handleIncoming: aConnection [
	"Dispatch this envelope to the connection handler made for its kind."
	^ self subclassResponsibility
]

{ #category : 'as yet unclassified' }
PRCWireMessage >> isHello [
	"Only the announcement answers true; the connection rejects a second hello before dispatch touches it."

	^ false
]

{ #category : 'wire' }
PRCWireMessage >> observeAbandonedWith: aCodec [
	"Walk my payload content looking for foreign descriptors to release."

	self wireValidatableValues do: [ :each | aCodec observeAbandonedReferencesIn: each ]

]

{ #category : 'decoding' }
PRCWireMessage >> validateForDispatch [
	"Check the fields the connection relies on when admitting work. STON
	 materializes slots without running a constructor, so decoding never
	 bypasses this."

	^ self
]

{ #category : 'wire' }
PRCWireMessage >> wireDecodeWith: aCodec depth: depth [
	"An envelope arrives with raw payload slots; the connection handler decodes
	 them when it admits the message, so the envelope itself passes through."

	^ self

]

{ #category : 'wire' }
PRCWireMessage >> wireEncodeWith: aCodec depth: depth publications: publications [
	"The wire form of an envelope is its own instance with the payload slots
	 replaced by codec-safe content; the wire codec writes the instance."

	self encodeWirePayloadsWith: [ :item |
		aCodec encode: item depth: depth + 1 publications: publications ].
	^ self

]

{ #category : 'decoding' }
PRCWireMessage >> wireValidatableValues [
	"Answer the slot values a wire codec must validate recursively when an
	 instance of this class crosses the wire."

	^ #(  )
]
