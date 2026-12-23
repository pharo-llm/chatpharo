Class {
	#name : 'ChatPharoToolConfirmationPresenterTest',
	#superclass : 'TestCase',
	#category : 'AI-ChatPharo-Tests-Spec',
	#package : 'AI-ChatPharo-Tests',
	#tag : 'Spec'
}

{ #category : 'tests' }
ChatPharoToolConfirmationPresenterTest >> testLongSourceCodeIsShownWhole [
	"The table clips long values: the user approved code whose end was hidden."

	| source presenter |
	source := 'longMethod' , String lf , (String new: 2000 withAll: $a) , String lf , 'theEnd'.
	presenter := ChatPharoToolConfirmationPresenter new.
	presenter argumentsDict: (Dictionary new
			 at: 'class_name' put: 'Foo';
			 at: 'source_code' put: source;
			 yourself).
	self assert: (presenter instVarNamed: #fullValueText) text asString equals: source withInternalLineEndings.

	presenter showFullValueOf: 'class_name'.
	self assert: (presenter instVarNamed: #fullValueText) text asString equals: 'Foo'
]
