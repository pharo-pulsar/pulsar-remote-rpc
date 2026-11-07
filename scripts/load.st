Metacello new
	baseline: 'PulsarRemoteRPC';
	repository: 'tonel://' , (FileLocator workingDirectory / 'src') fullName;
	onConflict: [ :ex | ex allow ];
	onWarning: [ :ex | ex resume ];
	load: 'tests'.
