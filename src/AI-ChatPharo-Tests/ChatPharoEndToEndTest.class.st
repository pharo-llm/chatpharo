"
I run whole conversations over real HTTP: a real `ChatPharoChat` and `ChatPharoTool`
talk to a small server in this image that plays the model from a script.

I am the server's delegate and also the confirmation gate, so a test decides what the
model answers and what the user allows, then checks what was really sent and changed.

I install fresh settings and a fresh confirmation for each test and put the originals
back, without writing to the user's settings file.
"
Class {
	#name : 'ChatPharoEndToEndTest',
	#superclass : 'TestCase',
	#instVars : [
		'server',
		'requests',
		'script',
		'chat',
		'agent',
		'decision',
		'askedTools',
		'errors',
		'originalSettings',
		'originalConfirmation'
	],
	#category : 'AI-ChatPharo-Tests-Tools',
	#package : 'AI-ChatPharo-Tests',
	#tag : 'Tools'
}

{ #category : 'private' }
ChatPharoEndToEndTest >> ask: aString [
	"Send aString as the user would and wait for the end of the turn."

	chat sendMessage: aString.
	self waitUntil: [ chat isAnswering not ]
]

{ #category : 'private' }
ChatPharoEndToEndTest >> assertToolMessagesAnswerCallsIn: messages [
	"Backends reject a conversation where a call has no result, or a result has no call."

	| pending |
	pending := OrderedCollection new.
	messages do: [ :each |
		(each at: 'role') = 'tool'
			ifTrue: [ self assert: (pending remove: (each at: 'tool_call_id') ifAbsent: [ nil ]) notNil ]
			ifFalse: [
				self assert: pending isEmpty.
				(each at: 'tool_calls' ifAbsent: [ #(  ) ]) do: [ :call | pending add: (call at: 'id') ] ] ].
	self assert: pending isEmpty
]

{ #category : 'scripting' }
ChatPharoEndToEndTest >> call: aToolName with: arguments [

	^ self callAll: { (aToolName -> (STONJSON toString: arguments)) }
]

{ #category : 'scripting' }
ChatPharoEndToEndTest >> callAll: associations [
	"The model asks for several tools in one reply. Each association is name -> JSON text."

	| calls |
	calls := associations withIndexCollect: [ :each :index |
		         Dictionary
			         with: 'id' -> ('call-' , requests size printString , '-' , index printString)
			         with: 'type' -> 'function'
			         with: 'function' -> (Dictionary with: 'name' -> each key with: 'arguments' -> each value) ].
	^ self reply: (Dictionary with: 'role' -> 'assistant' with: 'content' -> nil with: 'tool_calls' -> calls)
]

{ #category : 'gate' }
ChatPharoEndToEndTest >> confirmToolNamed: aToolName arguments: anArguments action: actionLabel summary: summaryString [

	askedTools add: aToolName.
	^ decision
]

{ #category : 'private' }
ChatPharoEndToEndTest >> createdClassName [

	^ 'ChatPharoEndToEndScratch'
]

{ #category : 'accessing' }
ChatPharoEndToEndTest >> expectedFailures [
	"Known bugs. Remove a selector from here when its bug is fixed.
	 - Invalid JSON arguments: ChatPharoTool still runs the tool, with a made-up 'error' argument.
	 - Retry: ChatPharoChat>>askAgent: repeats the whole turn, tools included, not the failed request."

	^ #( testInvalidArgumentsAreReportedInsteadOfRunningTheTool testRetryDoesNotRunAToolTwice )
]

{ #category : 'server' }
ChatPharoEndToEndTest >> handleRequest: aRequest [

	requests add: (STONJSON fromString: aRequest contents).
	^ script removeFirst value
]

{ #category : 'private' }
ChatPharoEndToEndTest >> lastMessages [

	^ requests last at: 'messages'
]

{ #category : 'private' }
ChatPharoEndToEndTest >> removeScratchClass [

	self class environment at: self createdClassName asSymbol ifPresent: [ :class | class removeFromSystem ].
	(PackageOrganizer default hasPackage: self createdClassName) ifTrue: [
		PackageOrganizer default removePackage: self createdClassName ]
]

{ #category : 'scripting' }
ChatPharoEndToEndTest >> reply: aMessage [

	^ ZnResponse ok: (ZnEntity json: (STONJSON toString:
			   (Dictionary with: 'choices' -> { (Dictionary with: 'message' -> aMessage) })))
]

{ #category : 'scripting' }
ChatPharoEndToEndTest >> say: aString [

	^ self reply: (Dictionary with: 'role' -> 'assistant' with: 'content' -> aString)
]

{ #category : 'running' }
ChatPharoEndToEndTest >> setUp [

	| settings port |
	super setUp.
	requests := OrderedCollection new.
	script := OrderedCollection new.
	askedTools := OrderedCollection new.
	errors := OrderedCollection new.
	decision := ChatPharoToolConfirmationDecision allow.

	originalSettings := ChatPharoSettings default.
	settings := ChatPharoSettings new.
	settings
		privateSetMemoryEnabled: false;
		privateSetConfirmBeforeMutatingTools: true;
		privateSetRetryEnabled: false;
		privateSetRetryBaseDelay: 0.
	ChatPharoSettings setDefault: settings.
	originalConfirmation := ChatPharoToolConfirmation default.
	ChatPharoToolConfirmation instVarNamed: 'Default' put: (ChatPharoToolConfirmation new
			 gate: self;
			 yourself).

	port := 42000 + 10000 atRandom.
	server := (ZnServer on: port)
		          bindingAddress: NetNameResolver loopBackAddress;
		          delegate: self;
		          start;
		          yourself.
	agent := ChatPharoScriptedAgent new
		         model: 'scripted';
		         yourself.
	self useTools: ChatPharoBrowserEnvironment new tools.
	chat := ChatPharoChat new
		        agent: agent;
		        yourself.
	chat whenErrorReceivedDo: [ :text | errors add: text ]
]

{ #category : 'running' }
ChatPharoEndToEndTest >> tearDown [

	chat ifNotNil: [ chat cancelMessage ].
	server ifNotNil: [ server stop ].
	self removeScratchClass.
	originalSettings ifNotNil: [ ChatPharoSettings setDefault: originalSettings ].
	originalConfirmation ifNotNil: [
		ChatPharoToolConfirmation instVarNamed: 'Default' put: originalConfirmation ].
	super tearDown
]

{ #category : 'tests' }
ChatPharoEndToEndTest >> testAccentsAndEmojiSurviveTheRoundTrip [

	| text |
	text := String streamContents: [ :stream |
		        stream nextPutAll: 'd', (String with: (Character value: 233)), 'j', (String with: (Character value: 224)), ' '.
		        #( 16r6F22 16r5B57 16r1F980 ) do: [ :code | stream nextPut: (Character value: code) ] ].
	script add: [ self say: text reversed ].
	self ask: text.
	self assert: (self lastMessages last at: 'content') equals: text.
	self assert: chat messages last answer equals: text reversed
]

{ #category : 'tests' }
ChatPharoEndToEndTest >> testCancelledQuestionDoesNotDisturbTheNextOne [

	| gate prompt |
	gate := Semaphore new.
	prompt := agent systemPrompt.
	script
		add: [
			gate wait.
			self say: 'too late' ];
		add: [ self say: 'second answer' ].
	chat sendMessage: 'first'.
	self waitUntil: [ requests notEmpty ].
	chat cancelMessage.
	gate signal.
	"A real agent opens a new connection for every turn."
	self useTools: #(  ).
	self ask: 'second'.
	self assert: chat messages last answer equals: 'second answer'.
	self assert: agent systemPrompt equals: prompt
]

{ #category : 'tests' }
ChatPharoEndToEndTest >> testFailureAfterAToolLeavesAConversationThatCanContinue [

	script
		add: [ self call: 'get_packages' with: Dictionary new ];
		add: [ ZnResponse serverError: 'boom' ];
		add: [ self say: 'back again' ].
	self ask: 'first'.
	self assert: errors size equals: 1.
	self ask: 'second'.
	self assert: chat messages last answer equals: 'back again'.
	self assertToolMessagesAnswerCallsIn: self lastMessages.
	self assert: (self lastMessages noneSatisfy: [ :each | (each at: 'role') = 'tool' ])
]

{ #category : 'tests' }
ChatPharoEndToEndTest >> testInvalidArgumentsAreReportedInsteadOfRunningTheTool [

	| runs |
	runs := 0.
	self useTools: { (ChatPharoClient name: 'wipe' description: 'd' parameters: Dictionary new block: [ :arguments | runs := runs + 1 ]) }.
	script
		add: [ self callAll: { ('wipe' -> '{"scope": ') } ];
		add: [ self say: 'sorry' ].
	self ask: 'go'.
	self assert: runs equals: 0.
	self assert: ((self lastMessages last at: 'content') includesSubstring: 'Invalid arguments')
]

{ #category : 'tests' }
ChatPharoEndToEndTest >> testModelBuildsAClassAndItsMethodInOneReply [

	| class |
	script
		add: [
			self callAll: {
					('create_class' -> (STONJSON toString: (Dictionary
							  with: 'class_name' -> self createdClassName
							  with: 'superclass' -> 'Object'
							  with: 'package' -> self createdClassName))).
					('add_method' -> (STONJSON toString: (Dictionary
							  with: 'class_name' -> self createdClassName
							  with: 'source_code' -> ('answer' , String lf , '	^ 6 * 7')))) } ];
		add: [ self say: 'Done' ].
	self ask: 'Build it'.

	class := self class environment at: self createdClassName asSymbol ifAbsent: [ nil ].
	self assert: class notNil.
	self assert: (class new perform: #answer) equals: 42.
	self assert: askedTools asArray equals: #( 'create_class' 'add_method' ).
	self assertToolMessagesAnswerCallsIn: self lastMessages.
	self assert: chat messages last answer equals: 'Done'
]

{ #category : 'tests' }
ChatPharoEndToEndTest >> testModelThatNeverStopsCallingToolsIsStopped [

	ChatPharoSettings default instVarNamed: 'maximumIterations' put: 3.
	30 timesRepeat: [
		script add: [
			(requests last at: 'tool_choice' ifAbsent: [ nil ]) = 'none'
				ifTrue: [ self say: 'I give up' ]
				ifFalse: [ self call: 'get_packages' with: Dictionary new ] ] ].
	self ask: 'loop'.
	self assert: chat messages last answer equals: 'I give up'.
	self assert: requests size equals: 5.
	self assertToolMessagesAnswerCallsIn: self lastMessages
]

{ #category : 'tests' }
ChatPharoEndToEndTest >> testRefusedToolChangesNothingAndTheModelReadsWhy [

	decision := ChatPharoToolConfirmationDecision denyBecause: 'extend the existing class instead'.
	script
		add: [
			self call: 'create_class' with: (Dictionary
					 with: 'class_name' -> self createdClassName
					 with: 'superclass' -> 'Object'
					 with: 'package' -> self createdClassName) ];
		add: [ self say: 'Understood' ].
	self ask: 'Build it'.
	self deny: (self class environment includesKey: self createdClassName asSymbol).
	self assert: ((self lastMessages last at: 'content') includesSubstring: 'extend the existing class instead')
]

{ #category : 'tests' }
ChatPharoEndToEndTest >> testRetryDoesNotRunAToolTwice [
	"The backend fails once, after the tool has run. Retrying must resend the result, not repeat the effect."

	| runs answer |
	runs := 0.
	ChatPharoSettings default privateSetRetryEnabled: true.
	self useTools: { (ChatPharoClient name: 'pay' description: 'd' parameters: Dictionary new block: [ :arguments |
			  runs := runs + 1.
			  'paid' ]) }.
	answer := [
	          (self lastMessages last at: 'role') = 'tool'
		          ifTrue: [ self say: 'Paid' ]
		          ifFalse: [ self call: 'pay' with: Dictionary new ] ].
	script
		add: answer;
		add: [
			(ZnResponse statusLine: (ZnStatusLine code: 503))
				entity: (ZnEntity text: 'busy');
				yourself ];
		add: answer;
		add: answer.
	self ask: 'Pay once'.
	self assert: chat messages last answer equals: 'Paid'.
	self assert: runs equals: 1
]

{ #category : 'private' }
ChatPharoEndToEndTest >> useTools: tools [

	agent client: (ChatPharoTool
			 baseURL: (ZnUrl fromString: 'http://127.0.0.1:' , server port printString , '/v1')
			 system: 'You are a test.'
			 tools: tools)
]

{ #category : 'private' }
ChatPharoEndToEndTest >> waitUntil: aBlock [

	| deadline |
	deadline := DateAndTime now + 8 seconds.
	[ aBlock value ] whileFalse: [
		self assert: DateAndTime now < deadline description: 'The conversation did not progress'.
		(Delay forMilliseconds: 10) wait ]
]
