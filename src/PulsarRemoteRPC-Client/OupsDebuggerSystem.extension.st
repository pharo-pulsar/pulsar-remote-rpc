Extension { #name : 'OupsDebuggerSystem' }

{ #category : '*PulsarRemoteRPC-Client' }
OupsDebuggerSystem >> openDebuggerOnRequest: aDebugRequest [
	"Prepare the opening of a debugger, and delegate the debugger selection and opening to a strategy"

	<debuggerCompleteToSender>
	aDebugRequest exception remoteDebugSession ifNotNil: [ :remote | ^ remote openDebugger ].
	aDebugRequest debugSession logStackToFileIfNeeded.
	self performPreDebugActionsIn: aDebugRequest.
	self ensureExceptionIn: aDebugRequest debugSession.
	self debuggerSelectionStrategy openDebuggerForSession: aDebugRequest debugSession.
	self suspendDebuggedProcess: aDebugRequest
]
