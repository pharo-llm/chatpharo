Class {
	#name : 'ChatPharoBenchmarkRunnerTest',
	#superclass : 'TestCase',
	#category : 'AI-ChatPharo-Benchmarks-Tests',
	#package : 'AI-ChatPharo-Benchmarks-Tests'
}

{ #category : 'tests' }
ChatPharoBenchmarkRunnerTest >> testErrorOfACaseIsReported [

	self should: [ ChatPharoBenchmarkRunner basicNew value: [ Error signal: 'boom' ] withTimeoutSeconds: 5 ] raise: Error
		whoseDescriptionIncludes: 'boom' description: 'the error of the case'
]

{ #category : 'tests' }
ChatPharoBenchmarkRunnerTest >> testSlowCaseTimesOut [

	self should: [ ChatPharoBenchmarkRunner basicNew value: [ (Delay forSeconds: 10) wait ] withTimeoutSeconds: 1 ] raise: Error
		whoseDescriptionIncludes: 'timed out' description: 'the timeout'
]

{ #category : 'tests' }
ChatPharoBenchmarkRunnerTest >> testValueOfACase [

	self assert: (ChatPharoBenchmarkRunner basicNew value: [ 42 ] withTimeoutSeconds: 5) equals: 42
]
