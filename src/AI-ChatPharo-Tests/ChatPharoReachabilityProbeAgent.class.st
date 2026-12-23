Class {
	#name : 'ChatPharoReachabilityProbeAgent',
	#superclass : 'ChatPharoScriptedAgent',
	#classInstVars : [
		'onCheck'
	],
	#category : 'AI-ChatPharo-Tests-Mock',
	#package : 'AI-ChatPharo-Tests',
	#tag : 'Mock'
}

{ #category : 'api' }
ChatPharoReachabilityProbeAgent class >> isReachable [

	^ onCheck ifNil: [ true ] ifNotNil: [ onCheck value ]
]

{ #category : 'accessing' }
ChatPharoReachabilityProbeAgent class >> onCheck: aBlock [

	onCheck := aBlock
]
