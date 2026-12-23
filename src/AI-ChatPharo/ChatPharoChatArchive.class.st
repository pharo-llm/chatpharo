"
I keep conversations on disk so they survive what an in-memory chat does not:
closing the ChatPharo window, restarting the image, or pulling a new version of
ChatPharo.

Each chat is one JSON file in my directory, named after the chat's id:

	{ ""id"": …, ""title"": …, ""messages"": [ OpenAI-style messages ] }

The messages are the LLM history, tool calls and results included, so a
restored chat is not just readable: the model continues it with full context.

A chat whose tab was closed moves to my `closed` subdirectory: it is no longer
restored with the session, but it can be reopened.

`ChatPharo default` restores my chats when it is created, which is how history
is fed into the chats before the first window opens.

```smalltalk
ChatPharoChatArchive default savedChats
```
"
Class {
	#name : 'ChatPharoChatArchive',
	#superclass : 'Object',
	#instVars : [
		'directory'
	],
	#category : 'AI-ChatPharo',
	#package : 'AI-ChatPharo'
}

{ #category : 'instance creation' }
ChatPharoChatArchive class >> default [

	^ self directory: ChatPharoSettings settingsDirectory / 'chats'
]

{ #category : 'instance creation' }
ChatPharoChatArchive class >> directory: aFileReference [

	^ self new
		  setDirectory: aFileReference;
		  yourself
]

{ #category : 'private' }
ChatPharoChatArchive >> chatFromFile: aFileReference [
	"Answer the chat stored in aFileReference, or nil when the file is not a readable chat."

	| entry |
	entry := [ STONJSON fromString: aFileReference contents ]
		         on: STONReaderError
		         do: [ :error |
			         ChatPharoLogger logSystem: 'Unreadable chat file skipped' details: (Dictionary
					          with: 'file' -> aFileReference fullName
					          with: 'error' -> error messageText).
			         ^ nil ].
	^ ChatPharoChat fromArchiveEntry: entry
]

{ #category : 'private' }
ChatPharoChatArchive >> chatFiles [
	^ self chatFilesIn: directory
]

{ #category : 'private' }
ChatPharoChatArchive >> chatFilesIn: aDirectory [
	"Oldest first, so restored tabs keep the order in which the chats were last used."

	aDirectory exists ifFalse: [ ^ #(  ) ].
	^ (aDirectory filesMatching: '*.json') sorted: [ :a :b | a modificationTime <= b modificationTime ]
]

{ #category : 'accessing' }
ChatPharoChatArchive >> directory [

	^ directory
]

{ #category : 'private' }
ChatPharoChatArchive >> fileFor: aChat [

	^ directory / (aChat id , '.json')
]

{ #category : 'accessing' }
ChatPharoChatArchive >> maximumRestoredChats [

	^ 20
]

{ #category : 'removing' }
ChatPharoChatArchive >> remove: aChat [

	(self fileFor: aChat) deleteIfAbsent: [  ]
]

{ #category : 'saving' }
ChatPharoChatArchive >> save: aChat [
	"Write aChat to disk. A chat nobody wrote in yet is not worth a file."

	self save: aChat in: directory
]

{ #category : 'private' }
ChatPharoChatArchive >> save: aChat in: aDirectory [

	aChat hasConversation ifFalse: [ ^ self ].
	aDirectory ensureCreateDirectory.
	(aDirectory / (aChat id , '.json'))
		ensureDelete;
		writeStreamDo: [ :stream | stream nextPutAll: (STONJSON toString: aChat archiveEntry) ]
]

{ #category : 'accessing' }
ChatPharoChatArchive >> savedChats [
	"The most recently used chats, each bound to me so that it keeps saving itself."

	^ self chatsFromFiles: self chatFiles
]

{ #category : 'private' }
ChatPharoChatArchive >> chatsFromFiles: files [

	^ ((files last: (self maximumRestoredChats min: files size))
		   collect: [ :each | self chatFromFile: each ]
		   thenReject: [ :each | each isNil ]) collect: [ :each |
		  each
			  archive: self;
			  yourself ]
]

{ #category : 'initialization' }
ChatPharoChatArchive >> setDirectory: aFileReference [

	directory := aFileReference
]

{ #category : 'closing' }
ChatPharoChatArchive >> close: aChat [
	"Keep aChat, but do not restore it with the next session."

	self save: aChat in: self closedDirectory.
	self remove: aChat
]

{ #category : 'closing' }
ChatPharoChatArchive >> closedChats [
	"The most recently closed chats, the latest one first."

	^ (self chatsFromFiles: (self chatFilesIn: self closedDirectory)) reversed
]

{ #category : 'closing' }
ChatPharoChatArchive >> closedDirectory [

	^ directory / 'closed'
]

{ #category : 'removing' }
ChatPharoChatArchive >> removeClosedChats [

	(self chatFilesIn: self closedDirectory) do: [ :each | each ensureDelete ]
]

{ #category : 'closing' }
ChatPharoChatArchive >> reopen: aChat [

	self save: aChat.
	(self closedDirectory / (aChat id , '.json')) deleteIfAbsent: [  ]
]
