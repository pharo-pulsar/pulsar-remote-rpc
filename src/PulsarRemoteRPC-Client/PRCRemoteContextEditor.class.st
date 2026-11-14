Class {
	#name : 'PRCRemoteContextEditor',
	#superclass : 'PulsarContextEditor',
	#category : 'PulsarRemoteRPC-Client',
	#package : 'PulsarRemoteRPC-Client'
}

{ #category : 'updating' }
PRCRemoteContextEditor >> updateEditor [
	| source range method |
	source := self model sourceCode.
	source ifNil: [ ^ self ].
	method := [ self model method ] on: Error do: [ :ignored | nil ].
	method ifNotNil: [
		[ editorPresenter beForMethod: method ] on: Error do: [ :ignored | nil ] ].
	editorPresenter text: source.
	range := self model selectedCodeRange.
	( range notNil and: [ range first isInteger and: [ range last isInteger ] ] )
		ifTrue: [
			editorPresenter
				addTextSegmentDecoration: ( SpTextPresenterDecorator forHighlight
					interval: ( range first to: ( ( range last + 1 ) min: source size ) );
					yourself );
				scrollValue: 0 @ ( source lineNumberCorrespondingToIndex: range first ) ].
	self installIconStyler
]

{ #category : 'accessing' }
PRCRemoteContextEditor >> updateModel: aString [
	"Remote frames are read-only: the method lives in the other image."
	[ self notificationCenter inform: 'Remote contexts are read-only' ]
		on: Error do: [ :ignored | nil ].
	^ false
]
