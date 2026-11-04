| port remote collection |
port := (FileLocator workingDirectory / 'ready.txt') readStreamDo: [ :stream | stream upToEnd asInteger ].
remote := PRCConnection connectTo: '127.0.0.1' port: port dispatcher: PRCDispatcher new.
collection := (remote environment at: #OrderedCollection) new.
collection add: 42.
remote call: 'recordCrashSession' with: nil timeoutMilliseconds: 3000.
"Exit the VM with live proxies and without calling PRCConnection>>close."
Smalltalk exitSuccess.
