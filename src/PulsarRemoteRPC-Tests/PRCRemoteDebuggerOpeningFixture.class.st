"
Ends its remote session immediately before creating a real window, exercising the debugger open/end race on the GTK UI process.
"
Class {
	#name : 'PRCRemoteDebuggerOpeningFixture',
	#superclass : 'PRCRemoteDebugger',
	#category : 'PulsarRemoteRPC-Tests',
	#package : 'PulsarRemoteRPC-Tests'
}

{ #category : 'showing' }
PRCRemoteDebuggerOpeningFixture >> asWindow [

	self model entity markEnded.
	^ super asWindow
]
