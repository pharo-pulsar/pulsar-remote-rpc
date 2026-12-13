Class {
	#name : 'PRCRemoteContextAcceptTest',
	#superclass : 'TestCase',
	#instVars : [
		'session',
		'debuggerModel',
		'contextModel',
		'editor',
		'buffer',
		'notices',
		'originalFrame',
		'refreshedFrame',
		'originalInteraction'
	],
	#category : 'PulsarRemoteRPC-Tests',
	#package : 'PulsarRemoteRPC-Tests'
}

{ #category : 'private' }
PRCRemoteContextAcceptTest >> frame: identifierInteger source: sourceString block: blockBoolean [
	| frame |

	frame := PRCRemoteContext on: session descriptor: (Dictionary newFrom: {
		'frameId' -> identifierInteger. 'index' -> 1.
		'class' -> 'PRCContextEditFixture'. 'side' -> 'instance'.
		'selector' -> 'editValue'. 'block' -> blockBoolean.
		'sourceStart' -> 1. 'sourceEnd' -> 1 }).
	frame metadata at: #frameValues put: (Dictionary newFrom: { 'source' -> sourceString }).
	^ frame
]

{ #category : 'running' }
PRCRemoteContextAcceptTest >> setUp [

	super setUp.
	session := PRCContextEditSessionStub new.
	notices := PRCContextEditNotifications new.
	originalFrame := self frame: 1 source: 'editValue ^ 1 / 0' block: false.
	refreshedFrame := self frame: 2 source: 'editValue ^ 42' block: false.
	session frames: { originalFrame }.
	session nextFrames: { refreshedFrame }.
	debuggerModel := PRCRemoteDebuggerModel newEnvironment: PvEnvironmentModel onSystem entity: session.
	contextModel := PRCContextEditModelFixture
		newEnvironment: PvEnvironmentModel onSystem
		debuggerModel: debuggerModel
		context: originalFrame.
	contextModel compilationNotifier: notices.
	buffer := PRCContextEditBuffer new.
	buffer text: 'editValue ^ 42'.
	originalInteraction := Object new.
	buffer interactionModel: originalInteraction.
	editor := PRCContextEditEditorFixture basicNew.
	editor configureModel: contextModel buffer: buffer center: notices
]

{ #category : 'tests' }
PRCRemoteContextAcceptTest >> testAcceptCompilesRestartsAndRebinds [
	| oldStack |

	oldStack := debuggerModel stack.
	self assert: editor saveContent.
	self assert: session compileCount equals: 1.
	self assert: session restartCount equals: 1.
	self assert: session inputContext identicalTo: originalFrame.
	self assert: session inputSource equals: buffer text.
	self assert: contextModel entity identicalTo: refreshedFrame.
	self assert: contextModel sourceCode equals: 'editValue ^ 42'.
	self deny: debuggerModel stack identicalTo: oldStack.
	self assert: debuggerModel stack first entity identicalTo: refreshedFrame.
	self assert: buffer interactionModel identicalTo: originalInteraction.
	self deny: editor isDirty.
	self assert: buffer decorationsRemoved.
	self assert: notices messages isEmpty.
	self assert: (notices announcements anySatisfy: [ :each | each isKindOf: PulsarDebuggerContextChanged ])
]

{ #category : 'tests' }
PRCRemoteContextAcceptTest >> testBlockWithLiveHomeCanBeAccepted [
	| block |

	block := self frame: 3 source: 'editValue ^ [ 1 / 0 ] value' block: true.
	block activeHome: originalFrame.
	contextModel entity: block.
	session frames: { block. originalFrame }.
	self assert: contextModel canBeCompiled.
	self assert: editor saveContent.
	self assert: session inputContext identicalTo: block.
	self assert: contextModel entity identicalTo: refreshedFrame.
	self assert: session restartCount equals: 1
]

{ #category : 'tests' }
PRCRemoteContextAcceptTest >> testBlockWithoutLiveHomeCannotBeAccepted [
	| block |

	block := self frame: 3 source: 'editValue ^ [ 1 / 0 ] value' block: true.
	contextModel entity: block.
	self deny: contextModel canBeCompiled.
	self deny: editor saveContent.
	self assert: session compileCount equals: 0.
	self assert: (notices messages last includesSubstring: 'home of this block')
]

{ #category : 'tests' }
PRCRemoteContextAcceptTest >> testCompileFailureKeepsEditedTextAndInteraction [
	| source |

	source := 'editValue ^ ('.
	buffer text: source.
	session compileResult: false.
	self deny: editor saveContent.
	self assert: session compileCount equals: 1.
	self assert: session restartCount equals: 0.
	self assert: contextModel entity identicalTo: originalFrame.
	self assert: buffer text equals: source.
	self assert: editor isDirty.
	self deny: buffer decorationsRemoved.
	self assert: buffer interactionModel identicalTo: originalInteraction.
	self assert: notices messages notEmpty.
	self assert: notices announcements isEmpty
]

{ #category : 'tests' }
PRCRemoteContextAcceptTest >> testEndedSessionIsRefusedBeforeCompilation [

	session live: false.
	self deny: editor saveContent.
	self assert: session compileCount equals: 0.
	self assert: session restartCount equals: 0.
	self assert: editor isDirty.
	self assert: (notices messages last includesSubstring: 'no longer live')
]

{ #category : 'tests' }
PRCRemoteContextAcceptTest >> testRestartFailureReportsCompilationWithoutDiscardingEdits [

	session failRestart: true.
	self deny: editor saveContent.
	self assert: session compileCount equals: 1.
	self assert: session restartCount equals: 1.
	self assert: contextModel entity identicalTo: originalFrame.
	self assert: (notices messages last includesSubstring: 'was compiled').
	self assert: buffer text equals: 'editValue ^ 42'.
	self assert: editor isDirty.
	self assert: notices announcements isEmpty.
	self assert: buffer interactionModel identicalTo: originalInteraction
]
