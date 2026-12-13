Class {
	#name : 'PRCContextEditEditorFixture',
	#superclass : 'PRCRemoteContextEditor',
	#instVars : [
		'testModel',
		'testCenter',
		'testDirty'
	],
	#category : 'PulsarRemoteRPC-Tests',
	#package : 'PulsarRemoteRPC-Tests'
}

{ #category : 'testing' }
PRCContextEditEditorFixture >> configureModel: modelObject buffer: bufferObject center: centerObject [

	testModel := modelObject.
	editorPresenter := bufferObject.
	testCenter := centerObject.
	testDirty := true
]

{ #category : 'testing' }
PRCContextEditEditorFixture >> installIconStyler [
	"No native code presenter is constructed by this fixture."
]

{ #category : 'testing' }
PRCContextEditEditorFixture >> isDirty [

	^ testDirty
]

{ #category : 'accessing' }
PRCContextEditEditorFixture >> model [

	^ testModel
]

{ #category : 'accessing' }
PRCContextEditEditorFixture >> notificationCenter [

	^ testCenter
]

{ #category : 'testing' }
PRCContextEditEditorFixture >> unmarkDirty [

	testDirty := false
]

{ #category : 'testing' }
PRCContextEditEditorFixture >> updateAfterSubmit: aBoolean [
	"Native toolbar refresh is outside this socket-free submit fixture."
]
