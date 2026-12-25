"
I check what every built-in tool must respect, whoever wrote it. A new tool is covered
as soon as `ChatPharoToolbox` offers it.
"
Class {
	#name : 'ChatPharoToolContractTest',
	#superclass : 'TestCase',
	#category : 'AI-ChatPharo-Tests-Tools',
	#package : 'AI-ChatPharo-Tests',
	#tag : 'Tools'
}

{ #category : 'accessing' }
ChatPharoToolContractTest >> expectedFailures [
	"Known bugs. Remove a selector from here when its bug is fixed.
	 - Temporal tools: createToolNamed:description:parameters:code: lacks a ^ and answers the registry.
	 - Sandbox: newConfiguredSandbox skips the default block lists, and matches names in the text."

	^ #( testCreatingATemporalToolTellsTheModelItWorked testSandboxFromSettingsRefusesDangerousCode )
]

{ #category : 'tests - sandbox' }
ChatPharoToolContractTest >> testSandboxFromSettingsRefusesDangerousCode [
	"The sandbox the tools really use, with every restriction of the settings switched on."

	| sandbox missed |
	sandbox := ChatPharoSettings new
		           privateSetSandboxRestrictFileSystem: true;
		           privateSetSandboxRestrictNetwork: true;
		           privateSetSandboxRestrictSystemAccess: true;
		           newConfiguredSandbox.
	missed := #( 'Smalltalk exitSuccess' 'Smalltalk snapshot: false andQuit: true' 'FileSystem disk workingDirectory children'
	             '''secret.txt'' asFileReference contents' '''http://example.com'' asUrl retrieveContents' 'Object removeFromSystem' )
		          select: [ :each | (sandbox validateCode: each) isValid ].
	self assert: missed asArray equals: #(  )
]

{ #category : 'tests' }
ChatPharoToolContractTest >> testCreatingATemporalToolTellsTheModelItWorked [

	| result |
	result := ChatPharoTemporalToolRegistry new
		          createToolNamed: 'double'
		          description: 'Doubles a number'
		          parameters: nil
		          code: '(arguments at: ''n'') * 2'.
	self assert: result isDictionary.
	self assert: (result at: 'success')
]

{ #category : 'tests' }
ChatPharoToolContractTest >> testNamesAreUniqueAndAcceptedByEveryBackend [

	| names |
	names := self tools collect: [ :each | each name ].
	self assert: names asSet size equals: names size.
	names do: [ :each |
		self
			assert: ((each size between: 1 and: 64) and: [
					 each allSatisfy: [ :char | char asInteger < 128 and: [ char isAlphaNumeric or: [ '_-' includes: char ] ] ] ])
			description: each ]
]

{ #category : 'tests' }
ChatPharoToolContractTest >> testNoToolReturnsFromTheMethodThatDefinedIt [
	"A ^ in a tool's block returns from a method that ended long ago, so the model would only
	 read an internal error. Only running that very branch reveals it, hence this static check."

	| offenders |
	offenders := self tools select: [ :each | each block sourceNode hasNonLocalReturn ].
	self assert: (offenders collect: [ :each | each name ]) asArray equals: #(  )
]

{ #category : 'tests' }
ChatPharoToolContractTest >> testRequiredParametersAreDescribed [

	self tools do: [ :tool |
		| schema properties |
		schema := STONJSON fromString: (STONJSON toString: tool parameters).
		properties := schema at: 'properties' ifAbsent: [ Dictionary new ].
		self assert: (schema at: 'type') equals: 'object'.
		self assert: tool description isEmptyOrNil not description: tool name.
		(schema at: 'required' ifAbsent: [ #(  ) ]) do: [ :each |
			self assert: (properties includesKey: each) description: tool name , ' requires undescribed ' , each ] ]
]

{ #category : 'tests' }
ChatPharoToolContractTest >> testToolsNamedAfterAChangeAskTheUser [

	| confirmation unguarded |
	confirmation := ChatPharoToolConfirmation new.
	unguarded := self tools select: [ :tool |
		             (#( 'create' 'add' 'remove' 'rename' 'move' 'set' 'delete' 'click' 'type' 'close' ) includes:
			              (tool name copyUpTo: $_)) and: [
			             (tool isMutating or: [ confirmation isMutatingTool: tool name ]) not ] ].
	self assert: (unguarded collect: [ :each | each name ]) asArray equals: #(  )
]

{ #category : 'accessing' }
ChatPharoToolContractTest >> tools [

	^ ChatPharoToolbox new builtInTools
]
