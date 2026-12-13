"
A remote-class facade whose catalog fetch is controlled locally by a test block. It exercises single-flight waiting without a socket or peer image.
"
Class {
	#name : 'PRCCatalogWaitFixture',
	#superclass : 'PRCRemoteClass',
	#instVars : [
		'fetchBlock'
	],
	#category : 'PulsarRemoteRPC-Tests',
	#package : 'PulsarRemoteRPC-Tests'
}

{ #category : 'testing' }
PRCCatalogWaitFixture >> prcCatalogWaitMilliseconds [

	^ 500
]

{ #category : 'testing' }
PRCCatalogWaitFixture >> prcFetchBlock: aBlock [

	fetchBlock := aBlock
]

{ #category : 'testing' }
PRCCatalogWaitFixture >> prcFetchCatalogNow [

	^ fetchBlock value
]

{ #category : 'testing' }
PRCCatalogWaitFixture >> prcWaiterCount [

	^ catalogMutex critical: [ catalogWait size ]
]
