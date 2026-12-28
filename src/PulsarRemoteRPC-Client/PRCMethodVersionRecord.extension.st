Extension { #name : 'PRCMethodVersionRecord' }

{ #category : '*PulsarRemoteRPC-Client' }
PRCMethodVersionRecord >> asRingDefinition [
	self validate.
	^ (RGMethodDefinition
		className: self className
		selector: self selector
		isMeta: self isMeta)
		protocol: self protocol;
		stamp: self stamp;
		sourceCode: self sourceCode;
		yourself
]
