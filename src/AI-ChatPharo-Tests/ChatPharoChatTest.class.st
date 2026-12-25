Class {
	#name : 'ChatPharoChatTest',
	#superclass : 'TestCase',
	#instVars : [
		'chat',
		'mockApi'
	],
	#category : 'AI-ChatPharo-Tests-Spec',
	#package : 'AI-ChatPharo-Tests',
	#tag : 'Spec'
}

{ #category : 'running' }
ChatPharoChatTest >> setUp [

	super setUp.
	ChatPharoSettings default welcomeMessageEnabled: false.
	mockApi := ChatPharoMockAgent new.
	chat := ChatPharoChat new agent: mockApi
]

{ #category : 'running' }
ChatPharoChatTest >> tearDown [

        ChatPharoSettings resetDefault.
        super tearDown
]

{ #category : 'running' }
ChatPharoChatTest >> testAgentFailureReturnsErrorMessage [ 
    | failingAgent chat |
    failingAgent := ChatPharoNullAgent new.
    chat := ChatPharoChat new agent: failingAgent.

    chat sendMessage: 'this will fail'.

    [ (chat instVarNamed: #promptProcess) isTerminated ] whileFalse: [
        (Delay forMilliseconds: 10) wait
    ].

    self assert: (chat messages last answer includesSubstring: 'No backend is configured').
]

{ #category : 'running' }
ChatPharoChatTest >> testAgentSetsHistoryOnAccess [ 

    | nullAgent hist |
    nullAgent := ChatPharoNullAgent new.
    chat agent: nullAgent.
    hist := chat instVarNamed: #history.
    self assert: (chat agent history) == hist
]

{ #category : 'running' }
ChatPharoChatTest >> testCancelMessageTerminatesProcess [
	| procBefore |
	chat sendMessage: 'long task'.
	procBefore := chat instVarNamed: #promptProcess.
	chat cancelMessage.
	self assert: procBefore isTerminated.
]

{ #category : 'running' }
ChatPharoChatTest >> testCancelTwiceIsSafe [ 
    chat sendMessage: 'something long'.
    (Delay forMilliseconds: 10) wait.

    chat cancelMessage.
    chat cancelMessage.

    self assert: (chat instVarNamed: #promptProcess) isTerminated.
]

{ #category : 'running' }
ChatPharoChatTest >> testClearCacheForcesBackendCall [

        | firstSize |
        chat sendMessage: 'hello'.
        [ (chat instVarNamed: #promptProcess) isTerminated ] whileFalse: [ (Delay forMilliseconds: 10) wait ].
        firstSize := mockApi history size.

        chat clearCache.
        chat sendMessage: 'hello'.
        [ (chat instVarNamed: #promptProcess) isTerminated ] whileFalse: [ (Delay forMilliseconds: 10) wait ].

        self assert: mockApi history size equals: firstSize + 1.

        chat sendMessage: 'hello'.

        self assert: mockApi history size equals: firstSize + 1.
]

{ #category : 'running' }
ChatPharoChatTest >> testClearChatClearsCache [ 

        | firstSize |
        chat sendMessage: 'hello'.
        [ (chat instVarNamed: #promptProcess) isTerminated ] whileFalse: [ (Delay forMilliseconds: 10) wait ].
        firstSize := mockApi history size.

        chat clearChat.

        self assert: mockApi history size equals: firstSize .
]

{ #category : 'running' }
ChatPharoChatTest >> testClearChatEmptiesMessagesAndStopsProcess [ 

	chat sendMessage: 'Hello'.
	(Delay forMilliseconds: 10) wait.
	self assert: chat messages notEmpty.
	chat clearChat.
	self assert: chat messages isEmpty.
]

{ #category : 'running' }
ChatPharoChatTest >> testEmptyMessageDoesNotCrash [ 

    chat sendMessage: ''.

    [
        (chat instVarNamed: #promptProcess) isTerminated
    ] whileFalse: [ (Delay forMilliseconds: 10) wait ].

    self assert: (chat messages select: [:msg | msg content notEmpty]) isEmpty.
]

{ #category : 'running' }
ChatPharoChatTest >> testExportAsJsonIncludesMessages [ 

    | json data |
    chat addUserMessage: 'hello'.
    chat addAssistantMessage: 'world'.
    json := chat exportAsJson.
    data := STONJSON fromString: json.
    self assert: data size equals: 2.
    self assert: (data first at: 'role') equals: 'user'.
    self assert: (data second at: 'content') equals: 'world'.
]

{ #category : 'running' }
ChatPharoChatTest >> testExportAsJsonIncludesToolCalls [

    | json data call hist |
    call := ChatPharoHistorySaverToolCall
        id: '1'
        functionName: 'fn'
        arguments: '{}'
        content: 'out'.
    hist := chat instVarNamed: #history.
    hist addMessage: (ChatPharoHistoryMessage
        role: 'assistant'
        content: nil
        toolCalls: { call }).
    json := chat exportAsJson.
    data := STONJSON fromString: json.
    self assert: ((data first at: 'tool_calls') first at: 'id') equals: '1'.
]

{ #category : 'running' }
ChatPharoChatTest >> testHandlesManySequentialMessages [

    1 to: 20 do: [ :i |
        chat sendMessage: 'msg', i asString.
        [ (chat instVarNamed: #promptProcess) isTerminated ]
            whileFalse: [ (Delay forMilliseconds: 10) wait ].
    ].

    self assert: chat messages size equals: 20.
    self assert: mockApi history size equals: 20.
]

{ #category : 'running' }
ChatPharoChatTest >> testImportFromJsonSkipsConsecutiveDuplicateHistoryEntries [

    | json |
    json := STONJSON toString: {
        (Dictionary new
            at: 'role' put: 'user';
            at: 'content' put: 'what is 2 + 2';
            yourself).
        (Dictionary new
            at: 'role' put: 'user';
            at: 'content' put: 'what is 2 + 2';
            yourself).
        (Dictionary new
            at: 'role' put: 'assistant';
            at: 'content' put: '2 + 2 = 4';
            yourself).
        (Dictionary new
            at: 'role' put: 'assistant';
            at: 'content' put: '2 + 2 = 4';
            yourself)
    } asArray.

    chat importFromJson: json.

    self assert: chat messages size equals: 1.
    self assert: chat messages first content equals: 'what is 2 + 2'.
    self assert: chat messages first answer equals: '2 + 2 = 4'.
    self assert: chat historyMessages size equals: 2.
]

{ #category : 'running' }
ChatPharoChatTest >> testManyChatsRemainIsolated [

	| chats |
	chats := (1 to: 5) collect: [ :i |
		         ChatPharoChat new agent: ChatPharoMockAgent new ].

	1 to: 5 do: [ :i | (chats at: i) sendMessage: 'msg' , i asString ].

	[
		chats allSatisfy: [ :c |
			(c instVarNamed: #promptProcess) isTerminated ] ] whileFalse: [
		(Delay forMilliseconds: 10) wait ].

	self assert: (chats allSatisfy: [ :c | c messages size = 1 ]).
	self assert:
		(chats collect: [ :c | c messages last answer ]) asSet size = 5
]

{ #category : 'running' }
ChatPharoChatTest >> testMockAgentSetsAssistantLabel [
    chat sendMessage: 'hi'.

    [
        (chat instVarNamed: #promptProcess) isTerminated
    ] whileFalse: [ (Delay forMilliseconds: 10) wait ].

    self assert: (chat messages last assistantLabel) equals: 'Assistant'.
]

{ #category : 'running' }
ChatPharoChatTest >> testMultipleChatsDoNotShareState [

	| chat1 chat2 |
	chat1 := ChatPharoChat new agent: ChatPharoMockAgent new.
	chat2 := ChatPharoChat new agent: ChatPharoMockAgent new.

	chat1 sendMessage: 'hello from chat1'.
	chat2 sendMessage: 'hello from chat2'.

	[
		(chat1 instVarNamed: #promptProcess) isTerminated and: [
			(chat2 instVarNamed: #promptProcess) isTerminated ] ] whileFalse: [
		(Delay forMilliseconds: 10) wait ].

	self assert: chat1 messages size = 1.
	self assert: chat2 messages size = 1
]

{ #category : 'running' }
ChatPharoChatTest >> testMultipleConcurrentMessagesHandledSafely [ 

    chat sendMessage: 'first'.
    chat sendMessage: 'second'.

    [
        (chat instVarNamed: #promptProcess) isTerminated
    ] whileFalse: [ (Delay forMilliseconds: 10) wait ].

    self assert: chat messages size >= 1.
]

{ #category : 'running' }
ChatPharoChatTest >> testNewAgentInheritsExistingHistory [

    | secondAgent hist |
    chat sendMessage: 'hi'.
    chat waitForPromptProcessDone.
    hist := chat instVarNamed: #history.
    secondAgent := ChatPharoNullAgent new.
    chat agent: secondAgent.
    chat agent.
    self assert: secondAgent history == hist.
]

{ #category : 'running' }
ChatPharoChatTest >> testNullAgentSetsAssistantBotLabel [ 
    | nullAgent |
    nullAgent := ChatPharoNullAgent new.
    chat agent: nullAgent.
    chat sendMessage: 'hi'.

    [
        (chat instVarNamed: #promptProcess) isTerminated
    ] whileFalse: [ (Delay forMilliseconds: 10) wait ].

    self assert: (chat messages last assistantLabel) equals: 'Assistant bot'.
]

{ #category : 'running' }
ChatPharoChatTest >> testRecoveryAfterFailureAllowsSubsequentMessages [

    | failingChat |
    failingChat := ChatPharoChat new agent: ChatPharoNullAgent new.

    failingChat sendMessage: 'fail'.

    [ (failingChat instVarNamed: #promptProcess) isTerminated ]
        whileFalse: [ (Delay forMilliseconds: 10) wait ].

    failingChat agent: ChatPharoMockAgent new.
    failingChat sendMessage: 'ok'.

    [ (failingChat instVarNamed: #promptProcess) isTerminated ]
        whileFalse: [ (Delay forMilliseconds: 10) wait ].

    self assert: failingChat messages size equals: 2.
    self assert: failingChat messages last answer equals: '<<MOCK-DEFAULT-REPLY to: ok>>'.
]

{ #category : 'running' }
ChatPharoChatTest >> testSameQuestionInOngoingConversationIsAskedAgain [

	| firstSize |
	chat sendMessage: 'repeat'.
	chat waitForPromptProcessDone.
	firstSize := mockApi history size.

	chat sendMessage: 'repeat'.
	chat waitForPromptProcessDone.

	self assert: chat messages size equals: 2.
	self assert: mockApi history size equals: firstSize + 1
]

{ #category : 'running' }
ChatPharoChatTest >> testSendMessageAddsAssistantResponse [

	chat sendMessage: 'hi'.

	[ (chat instVarNamed: #promptProcess) isTerminated ] whileFalse: [
		(Delay forMilliseconds: 10) wait ].

	self assert: chat messages size equals: 1.
	self
		assert: chat messages last answer
		equals: '<<MOCK-DEFAULT-REPLY to: hi>>'
]

{ #category : 'running' }
ChatPharoChatTest >> testToolExecutionCallbackTriggered [

	| count toolAgent |
	count := 0.
	toolAgent := ChatPharoToolMockAgent new.
	chat agent: toolAgent.
	chat whenToolExecutionDo: [ count := count + 1 ].

	chat sendMessage: 'hi'.

	[ (chat instVarNamed: #promptProcess) isTerminated ] whileFalse: [ (Delay forMilliseconds: 10) wait ].

	self assert: count equals: 1
]

{ #category : 'running' }
ChatPharoChatTest >> testWelcomeMessageHasContentAndLabel [

    | chatWithWelcome firstMessage |
    ChatPharoSettings default welcomeMessageEnabled: true.
    chatWithWelcome := ChatPharoChat new agent: ChatPharoMockAgent new.
    self assert: chatWithWelcome messages size equals: 1.
    firstMessage := chatWithWelcome messages first.
    self assert: (firstMessage answer beginsWith: 'Welcome to ChatPharo!').
    self assert: firstMessage assistantLabel equals: 'ChatPharo'.
]

{ #category : 'running' }
ChatPharoChatTest >> testWelcomeMessageToggle [

    | withWelcome withoutWelcome |
    ChatPharoSettings default welcomeMessageEnabled: true.
    withWelcome := ChatPharoChat new agent: ChatPharoMockAgent new.
    self assert: withWelcome messages size equals: 1.
    ChatPharoSettings default welcomeMessageEnabled: false.
    withoutWelcome := ChatPharoChat new agent: ChatPharoMockAgent new.
    self assert: withoutWelcome messages isEmpty.
]

{ #category : 'running' }
ChatPharoChatTest >> testWhenAnswerReceivedBlockCalled [
    | called |
    called := false.

    chat whenAnswerReceivedDo: [ :msg | 
        called := msg answer = '<<MOCK-DEFAULT-REPLY to: hi>>' 
    ].

    chat sendMessage: 'hi'.

    [
        (chat instVarNamed: #promptProcess) isTerminated
    ] whileFalse: [ (Delay forMilliseconds: 10) wait ].

    self assert: called.

]

{ #category : 'tests - user name' }
ChatPharoChatTest >> testUserNameIgnoresOpeningsInsideWords [

	self assert: (chat userNameIn: 'Ask him Pharo questions') isNil.
	self assert: (chat userNameIn: 'I claim Pharo Rocks') isNil
]

{ #category : 'tests - user name' }
ChatPharoChatTest >> testUserNameIgnoresOrdinarySentences [

	#( 'I am getting an error' 'i''m lost' 'I am trying to load a package, why does it fail?' 'im stuck' 'call me back later'
	   'My name is not saved when I click Accept' 'I am' '' ) do: [ :each |
		self assert: (chat userNameIn: each) isNil description: each ]
]

{ #category : 'tests - user name' }
ChatPharoChatTest >> testUserNameIsFoundInIntroductions [

	{ ('My name is Ada Lovelace' -> 'Ada Lovelace').
	('my name is ada' -> 'ada').
	('Hi, I''m Ada, how do I sort a collection?' -> 'Ada').
	('I am Jean-Pierre and I use Pharo' -> 'Jean-Pierre').
	('You can call me Ada.' -> 'Ada').
	('I am stuck. I am Ada' -> 'Ada') } do: [ :each |
		self assert: (chat userNameIn: each key) equals: each value ]
]
