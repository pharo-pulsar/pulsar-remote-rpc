"
I render the Meta tab of a remote object by browsing the locally resolved counterpart of its remote class instead of a class object that does not exist here. The hierarchy, methods and sources shown are the ones that drive rendering of the proxy in this image. See PRCInspectionResolver.
"
Class {
	#name : 'PRCRemoteMetaBrowserPresenter',
	#superclass : 'StMetaBrowserPresenter',
	#category : 'PulsarRemoteRPC-Inspection',
	#package : 'PulsarRemoteRPC',
	#tag : 'Inspection'
}

{ #category : 'overridden' }
PRCRemoteMetaBrowserPresenter >> initializePresenters [

	| classHierarchy |
	classHierarchy := self model prcInspectionClass withAllSuperclasses reversed.

	classes := self newTreeTable
		           addStyle: 'stTree';
		           addColumn: (SpStringTableColumn title: 'Class hierarchy' evaluated: #name);
		           roots: { classHierarchy first };
		           children: [ :aClass | classHierarchy select: [ :subclass | subclass superclass == aClass ] ];
		           actions: self classListActions;
		           yourself.

	methods := self newFilteringList
		           addStyle: 'stList';
		           display: [ :each | each selector ];
		           actions: self methodListActions;
		           yourself.

	source := self newCode
		          addStyle: 'stCode';
		          lineNumbers: StPharoSettings codeShowLineNumbers;
		          beForScripting;
		          whenSubmitDo: [ :aString | self compile: aString ];
		          whenResetDo: [ self updateSourceWith: self selectedMethod ];
		          yourself.

	classes selectPath: (Array new: classHierarchy size withAll: 1) scrollToSelection: true
]
