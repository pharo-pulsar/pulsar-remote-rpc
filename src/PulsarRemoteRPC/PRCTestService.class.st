"Opt-in SUnit execution with copied, structured results."
Class {
	#name : #PRCTestService,
	#superclass : #Object,
	#category : #'PulsarRemoteRPC-Tests',
	#package : #PulsarRemoteRPC
}

{ #category : #registration }
PRCTestService class >> installOn: aDispatcher [
	^ self new installOn: aDispatcher
]

{ #category : #registration }
PRCTestService >> installOn: aDispatcher [
	aDispatcher register: 'Tests.run' do: [ :parameters | self run: parameters ].
	^ self
]

{ #category : #operations }
PRCTestService >> run: parameters [
	| className selectorName testClass selector result |
	(parameters isKindOf: Dictionary)
		ifFalse: [ self error: 'Expected test parameters' ].
	className := parameters at: 'class' ifAbsent: [ nil ].
	(className isString and: [ className isEmpty not ])
		ifFalse: [ self error: 'Expected a test class name string' ].
	selectorName := parameters at: 'selector' ifAbsent: [ nil ].
	(selectorName isNil or: [ selectorName isString and: [ selectorName isEmpty not ] ])
		ifFalse: [ self error: 'Expected a test selector string' ].
	testClass := Smalltalk allClasses
		detect: [ :each | each name asString = className ]
		ifNone: [ self error: 'Unknown test class: ', className ].
	(testClass inheritsFrom: TestCase)
		ifFalse: [ self error: 'Class is not a TestCase subclass' ].
	selectorName ifNil: [ result := testClass suite run ] ifNotNil: [
		selector := testClass testSelectors
			detect: [ :each | each asString = selectorName ]
			ifNone: [ self error: 'Unknown test selector: ', selectorName ].
		result := (testClass selector: selector) run ].
	^ Dictionary newFrom: {
		'class' -> className.
		'run' -> result runCount.
		'passed' -> result passedCount.
		'skipped' -> result skippedCount.
		'failures' -> (((result failures collect: [ :each | each selector asString ]) asSortedCollection) asArray).
		'errors' -> (((result errors collect: [ :each | each selector asString ]) asSortedCollection) asArray) }
]
