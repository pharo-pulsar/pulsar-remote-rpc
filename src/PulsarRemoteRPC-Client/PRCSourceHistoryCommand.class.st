"
Reads source history entirely in the method-owning target image. Returns serialized pointer-free version records so the client never resolves target source pointers.
"
Class {
	#name : 'PRCSourceHistoryCommand',
	#superclass : 'PRCRemoteCommand',
	#instVars : [
		'method',
		'available',
		'versions'
	],
	#category : 'PulsarRemoteRPC-Client',
	#package : 'PulsarRemoteRPC-Client'
}

{ #category : 'accessing' }
PRCSourceHistoryCommand >> arguments [

	^ { method }
]

{ #category : 'private' }
PRCSourceHistoryCommand >> currentVersion [

	^ PRCMethodVersionRecord
		className: method methodClass instanceSide name asString
		selector: method selector asString
		isMeta: method methodClass isMeta
		protocol: method protocolName asString
		stamp: ((method respondsTo: #timeStamp)
			ifTrue: [ method timeStamp ]
			ifFalse: [ '' ])
		sourceCode: method sourceCode
]

{ #category : 'execution' }
PRCSourceHistoryCommand >> execute [

	versions := OrderedCollection new.
	available := self sources respondsTo: #changeRecordsFor:.
	available
		ifTrue: [ self readChangeRecords ]
		ifFalse: [ self readCoreHistory ].
	versions ifEmpty: [
		available := false.
		versions add: self currentVersion ].
	^ STON toString: { available. versions asArray }
]

{ #category : 'private' }
PRCSourceHistoryCommand >> executionLane [

	^ 'bulk'
]

{ #category : 'accessing' }
PRCSourceHistoryCommand >> method: aMethod [

	method := aMethod
]

{ #category : 'accessing' }
PRCSourceHistoryCommand >> populateWith: anArray [

	method := anArray first
]

{ #category : 'private' }
PRCSourceHistoryCommand >> priorPointerFrom: tokens [
	| priorIndex pointer |

	priorIndex := tokens indexOf: #prior:.
	priorIndex > 0 ifTrue: [
		pointer := tokens at: priorIndex + 1.
		^ priorIndex + 2 = tokens size
			ifTrue: [
				self sources
					sourcePointerFromFileIndex: tokens last
					andPosition: pointer ]
			ifFalse: [ pointer ] ].
	((tokens size between: 7 and: 8) and: [
		(tokens at: tokens size - 5) = #methodsFor: and: [
			(tokens at: tokens size - 3) ~= #stamp: ] ]) ifTrue: [
		^ self sources
			sourcePointerFromFileIndex: tokens last
			andPosition: (tokens at: tokens size - 2) ].
	^ nil
]

{ #category : 'private' }
PRCSourceHistoryCommand >> readChangeRecords [

	versions addAll: ((self sources changeRecordsFor: method)
		collect: [ :record | self versionFromRecord: record ])
]

{ #category : 'private' }
PRCSourceHistoryCommand >> readCoreHistory [
	| pointer seen source tokens |

	available := #(sourcedDataAt: sourceCodeAt: sourcePointerFromFileIndex:andPosition:)
		allSatisfy: [ :selector | self sources respondsTo: selector ].
	available ifFalse: [ ^ self ].
	pointer := method sourcePointer.
	seen := Set new.
	[ pointer isInteger and: [ pointer > 0 ] ] whileTrue: [
		(seen includes: pointer) ifTrue: [
			self error: 'Cyclic source-history link on the target' ].
		seen add: pointer.
		source := self sources sourceCodeAt: pointer.
		source
			ifNil: [ pointer := nil ]
			ifNotNil: [
				tokens := OCParser parseLiterals: (self sources sourcedDataAt: pointer).
				versions add: (self versionFromSource: source tokens: tokens).
				pointer := self priorPointerFrom: tokens ] ]
]

{ #category : 'private' }
PRCSourceHistoryCommand >> sources [

	^ SourceFiles
]

{ #category : 'private' }
PRCSourceHistoryCommand >> versionFromRecord: aRecord [
	| isMeta fullName className |

	isMeta := aRecord isMetaClassChange.
	fullName := aRecord methodClassName asString.
	className := isMeta
		ifTrue: [ fullName copyUpTo: $  ]
		ifFalse: [ fullName ].
	^ PRCMethodVersionRecord
		className: className
		selector: aRecord methodSelector asString
		isMeta: isMeta
		protocol: aRecord protocol asString
		stamp: (aRecord stamp ifNil: [ '' ])
		sourceCode: aRecord string
]

{ #category : 'private' }
PRCSourceHistoryCommand >> versionFromSource: sourceString tokens: tokens [

	^ PRCMethodVersionRecord
		className: method methodClass instanceSide name asString
		selector: (OCParser parseMethodPattern: sourceString) asString
		isMeta: method methodClass isMeta
		protocol: (tokens after: #methodsFor: ifAbsent: [ '' ]) asString
		stamp: (tokens after: #stamp: ifAbsent: [ '' ])
		sourceCode: sourceString
]
