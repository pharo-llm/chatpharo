"
I keep the local developer ids in memory, so that tests never touch the user's file.
"
Class {
	#name : 'ChatPharoDeveloperConfigInMemory',
	#superclass : 'ChatPharoDeveloperConfig',
	#classInstVars : [
		'file'
	],
	#category : 'AI-ChatPharo-Tests-Mock',
	#package : 'AI-ChatPharo-Tests',
	#tag : 'Mock'
}

{ #category : 'accessing' }
ChatPharoDeveloperConfigInMemory class >> localTokensFileReference [

	^ file ifNil: [ file := FileSystem memory root / 'settings' / 'ids.txt' ]
]

{ #category : 'accessing' }
ChatPharoDeveloperConfigInMemory class >> reset [

	file := nil
]
