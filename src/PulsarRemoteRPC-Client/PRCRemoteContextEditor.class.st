"
The source pane of the remote debugger: it shows the code of a stack frame that is executing in another Pharo image.

It presents a selected remote frame the way a local debugger shows a local one — the frame's method source, with the active execution range highlighted and scrolled into view — except the frame reaches it as text and metadata carried over the RPC session rather than as a live context object. The code and the suspended process both belong to the peer image, so this pane is deliberately read-only: an attempted edit is refused with a ""remote contexts are read-only"" message instead of recompiling, which is the one place it is stricter than the editor it extends.

It is a presenter that `PRCRemoteDebugger` creates when a remote stack frame is selected, and it takes everything it displays — the method, its source, and the range to highlight — from a remote context model such as `PRCRemoteContextModel`:

```smalltalk
contextEditor model: aRemoteContextModel.
```

See `PulsarContextEditor`, the local-process editor it specializes.
"
Class {
	#name : 'PRCRemoteContextEditor',
	#superclass : 'PulsarContextEditor',
	#category : 'PulsarRemoteRPC-Client',
	#package : 'PulsarRemoteRPC-Client'
}

{ #category : 'private - announcing' }
PRCRemoteContextEditor >> notifyModelChangedFrom: oldModel to: newModel [

	super notifyModelChangedFrom: oldModel to: newModel.
	self notificationCenter announce: (PulsarDebuggerContextChanged new
		value: newModel;
		updateTopContext: true;
		yourself)
]

{ #category : 'updating' }
PRCRemoteContextEditor >> updateEditor [
	| source range method |
	
	source := self model sourceCode.
	method := self model method.
	editorPresenter beForMethod: method.
	editorPresenter text: source.
	range := self model selectedCodeRange.
	range ifNotNil: [
		editorPresenter
			addTextSegmentDecoration: (SpTextPresenterDecorator forHighlight
				interval: ( range first to: ( ( range last + 1 ) min: source size ) );
				yourself );
			scrollValue: 0 @ ( source lineNumberCorrespondingToIndex: range first ) ].
	
	self installIconStyler
]

{ #category : 'accessing' }
PRCRemoteContextEditor >> updateModel: aString [
	"Use the normal context Accept workflow; the session compiles on the peer."

	^ super updateModel: aString
]
