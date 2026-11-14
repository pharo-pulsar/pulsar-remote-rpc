Class {
	#name : 'PRCRemoteContextModel',
	#superclass : 'PulsarContextModel',
	#category : 'PulsarRemoteRPC-Client',
	#package : 'PulsarRemoteRPC-Client'
}

{ #category : 'accessing' }
PRCRemoteContextModel >> asClassModel [

	^ PvClassModel 
		newEnvironment: self environmentModel 
		entity: self methodClass
]

{ #category : 'accessing' }
PRCRemoteContextModel >> asMethodModel [
	^ self method
		ifNil: [ nil ]
		ifNotNil: [ :method | PvMethodModel newEnvironment: self environmentModel entity: method ]
]

{ #category : 'accessing' }
PRCRemoteContextModel >> canBeCompiled [
	^ self session isLive
]

{ #category : 'commands' }
PRCRemoteContextModel >> canExecuteCreateMissingMethodCommand [
	"Remote method creation from the debugger is not supported yet."
	^ false
]

{ #category : 'accessing' }
PRCRemoteContextModel >> canNotBeCompiledReason [
	"Live remote frames are not marked as uncompilable: the editor must keep
	 its normal styling. Saving is refused by canBeCompiled/updateWith:."
	^ self isPostMortem 
		ifTrue: [ 'Remote context is read-only' ] 
		ifFalse: [ nil ]
]

{ #category : 'accessing' }
PRCRemoteContextModel >> context [
	^ self entity
]

{ #category : 'styling' }
PRCRemoteContextModel >> installIconStylerOn: aPresenter [
	| method ast |
	method := self realMethod.
	method ifNil: [ ^ self ].
	ast := [ method ast ] on: Error do: [ :ignored | nil ].
	ast ifNil: [ ^ self ].
	[ IconStyler withSpecStaticStyler styleText: aPresenter withAst: ast ]
		on: Error do: [ :ignored | nil ].
	^ self
]

{ #category : 'accessing' }
PRCRemoteContextModel >> isContextStale [
	^ false
]

{ #category : 'accessing' }
PRCRemoteContextModel >> isPostMortem [
	^ self session isLive not
]

{ #category : 'accessing' }
PRCRemoteContextModel >> isSessionPostMortem [
	^ self session isLive not
]

{ #category : 'accessing' }
PRCRemoteContextModel >> method [
	^ self entity method
]

{ #category : 'accessing' }
PRCRemoteContextModel >> methodClass [
	^ self entity methodClass
]

{ #category : 'accessing' }
PRCRemoteContextModel >> methodClassName [
	^ self entity className
]

{ #category : 'accessing' }
PRCRemoteContextModel >> methodName [
	^ self entity selector
]

{ #category : 'accessing' }
PRCRemoteContextModel >> newMethodInteractionModel [
	^ self method
		ifNil: [ nil ]
		ifNotNil: [ :method | SpCodeMethodInteractionModel on: method ]
]

{ #category : 'accessing' }
PRCRemoteContextModel >> packageName [
	^ [ self entity methodClass package name asString ] on: Error do: [ :ignored | '' ]
]

{ #category : 'accessing' }
PRCRemoteContextModel >> protocolName [
	^ self entity protocol ifNil: [ '' ]
]

{ #category : 'accessing' }
PRCRemoteContextModel >> realMethod [
	^ self method
]

{ #category : 'accessing' }
PRCRemoteContextModel >> selectedCodeRange [
	^ self entity selectedCodeRange
]

{ #category : 'accessing' }
PRCRemoteContextModel >> sourceCode [
	^ self entity sourceCode ifNil: [ '' ]
]

{ #category : 'accessing' }
PRCRemoteContextModel >> topContext [
	^ self entity
]

{ #category : 'accessing' }
PRCRemoteContextModel >> updateEntityFromStack [
	"The remote model rebuilds the stack after each step."
	name := nil
]
