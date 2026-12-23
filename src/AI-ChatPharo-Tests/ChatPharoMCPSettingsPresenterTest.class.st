Class {
	#name : 'ChatPharoMCPSettingsPresenterTest',
	#superclass : 'TestCase',
	#category : 'AI-ChatPharo-Tests-Spec',
	#package : 'AI-ChatPharo-Tests',
	#tag : 'Spec'
}

{ #category : 'tests' }
ChatPharoMCPSettingsPresenterTest >> testDetailOfAServer [

	| presenter server detail |
	presenter := ChatPharoMCPSettingsPresenter on: ChatPharoSettings new.
	server := ChatPharoMCPServer new
		          name: 'Files';
		          command: 'npx';
		          yourself.
	detail := [
	          presenter updateDetailFor: server.
	          (presenter instVarNamed: #serverDetailText) text asString ].
	self assert: (detail value includesSubstring: 'Status: Disconnected').

	server instVarNamed: #lastError put: 'npx not found'.
	self assert: (detail value includesSubstring: 'npx not found')
]
