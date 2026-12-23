"
A rich Spec dialog the user sees before ChatPharo executes a mutating
tool on the live image. It replaces the minimal `UIManager default`
fallback with a proper Pharo-native confirmation UI:

- A headline with the action and the target (""Create class Foo in
  AI-ChatPharo-Examples"").
- The raw tool name, so power users can recognise what the model asked
  for.
- An arguments panel showing every argument the model sent, so the user
  can verify no surprise is hidden in a method body or a class name.
- A reason field: when the user denies, what they typed there is sent to
  the model with the refusal, so it learns *why* and can propose
  something else instead of retrying blindly.
- Three buttons:
    Allow               - run the tool this one time.
    Always in this chat - run and remember for the rest of the session.
    Deny                - cancel the tool. The model receives a
                          structured cancellation payload.

The class registers itself as the gate on `ChatPharoToolConfirmation`
when it is loaded (class-side `#initialize`), so merely loading the
Spec package is enough to upgrade the dialog. Tools dispatching from
forked processes call in via the class-side
`confirmToolNamed:arguments:action:summary:`, which defers the UI work
to the UI thread and blocks on a `Semaphore` until the user answers —
this is the same pattern `ChatPharoDefaultsProgressPresenter` uses for
progress updates, kept consistent across the codebase.
"
Class {
	#name : 'ChatPharoToolConfirmationPresenter',
	#superclass : 'SpPresenter',
	#instVars : [
		'toolName',
		'actionLabel',
		'summaryString',
		'argumentsDict',
		'headlineLabel',
		'toolNameLabel',
		'descriptionText',
		'argumentsTable',
		'allowButton',
		'alwaysButton',
		'denyButton',
		'decision',
		'reasonInput',
		'fullValueLabel',
		'fullValueText'
	],
	#category : 'AI-ChatPharo-Spec-Confirmation',
	#package : 'AI-ChatPharo-Spec',
	#tag : 'Confirmation'
}

{ #category : 'gate' }
ChatPharoToolConfirmationPresenter class >> confirmToolNamed: aToolName arguments: anArguments action: actionLabel summary: summaryString [
	"Gate entry point invoked by ChatPharoToolConfirmation. Tool calls
	 usually run in a forked background process, so we bring the dialog
	 onto the UI thread via `UIManager default defer:` and block the
	 caller on a Semaphore until the user clicks a button.

	 Edge case: if we are *already* on the UI process (e.g. called from a
	 menu handler), deferring + waiting would deadlock, so we just run
	 the dialog synchronously.

	 Returns a ChatPharoToolConfirmationDecision. Never nil."

	self isOnUIProcess ifTrue: [
		^ self runConfirmationFor: aToolName
			arguments: anArguments
			action: actionLabel
			summary: summaryString ].

	^ self deferConfirmationFor: aToolName
		arguments: anArguments
		action: actionLabel
		summary: summaryString
]

{ #category : 'gate' }
ChatPharoToolConfirmationPresenter class >> deferConfirmationFor: aToolName arguments: anArguments action: actionLabel summary: summaryString [
	"Defer the dialog onto the UI thread and block the caller on a
	 semaphore until the user answers."

	| semaphore answerHolder |
	semaphore := Semaphore new.
	answerHolder := Array new: 1.

	UIManager default defer: [
		[
			answerHolder at: 1 put: (self
				runConfirmationFor: aToolName
				arguments: anArguments
				action: actionLabel
				summary: summaryString) ]
			on: Error
			do: [ :e |
				ChatPharoLogger logFrontend: 'ToolConfirmation dialog crashed' details: (Dictionary new
						at: 'tool' put: aToolName;
						at: 'error' put: e messageText;
						at: 'signalContext' put: e signalContext printString;
						yourself).
				answerHolder at: 1 put: (ChatPharoToolConfirmationDecision
					denyWithReason: 'Confirmation dialog crashed: ', e messageText) ].
		semaphore signal ].

	semaphore wait.
	^ (answerHolder at: 1) ifNil: [ ChatPharoToolConfirmationDecision deny ]
]

{ #category : 'class initialization' }
ChatPharoToolConfirmationPresenter class >> initialize [
	"Install this presenter as the active gate on ChatPharoToolConfirmation
	 as soon as the class is loaded. This is the single line responsible
	 for swapping the UIManager-based fallback for the rich Spec dialog."

	ChatPharoToolConfirmation default gate: self
]

{ #category : 'gate' }
ChatPharoToolConfirmationPresenter class >> isOnUIProcess [
	"Return true if we are currently executing on the Morphic UI process.
	 Defensive: if the UIManager cannot report a UI process (headless,
	 or exotic image), fall back to false and let the deferred path
	 handle things."

	^ [
		| uiProcess |
		uiProcess := UIManager default uiProcess.
		uiProcess notNil and: [ Processor activeProcess == uiProcess ] ]
		on: Error
		do: [ false ]
]

{ #category : 'gate' }
ChatPharoToolConfirmationPresenter class >> runConfirmationFor: aToolName arguments: anArguments action: actionLabel summary: summaryString [
	"Build the presenter and open it modally. Meant to be called from the
	 UI process — synchronously returns a decision."

	| presenter |
	presenter := self new
		toolName: aToolName;
		actionLabel: actionLabel;
		summaryString: summaryString;
		argumentsDict: anArguments;
		yourself.
	presenter openModalDialog.
	^ presenter decision
]

{ #category : 'actions' }
ChatPharoToolConfirmationPresenter >> accept [

	decision := ChatPharoToolConfirmationDecision allow.
	ChatPharoLogger logFrontend: 'ToolConfirmation: Allow clicked' details: (Dictionary new
			at: 'tool' put: (toolName ifNil: [ '?' ]);
			at: 'decision' put: 'allow';
			yourself).
	self closeWindow
]

{ #category : 'actions' }
ChatPharoToolConfirmationPresenter >> acceptAlways [

	decision := ChatPharoToolConfirmationDecision always.
	ChatPharoLogger logFrontend: 'ToolConfirmation: Always Allow clicked' details: (Dictionary new
			at: 'tool' put: (toolName ifNil: [ '?' ]);
			at: 'decision' put: 'always';
			yourself).
	self closeWindow
]

{ #category : 'accessing' }
ChatPharoToolConfirmationPresenter >> actionLabel [

	^ actionLabel ifNil: [ 'Run tool' ]
]

{ #category : 'accessing' }
ChatPharoToolConfirmationPresenter >> actionLabel: aString [

		actionLabel := aString.
	headlineLabel ifNotNil: [ headlineLabel label: self actionLabel ]
]

{ #category : 'accessing' }
ChatPharoToolConfirmationPresenter >> argumentsDict [

	^ argumentsDict ifNil: [ Dictionary new ]
]

{ #category : 'accessing' }
ChatPharoToolConfirmationPresenter >> argumentsDict: aDictionary [

	argumentsDict := aDictionary.
	argumentsTable ifNotNil: [
		argumentsTable items: self argumentsRows.
		self selectLongestArgument ]
]

{ #category : 'private' }
ChatPharoToolConfirmationPresenter >> argumentsRows [
	"The table rows, each an Association key -> rendered value."

	^ self argumentsDict keys asSortedCollection asOrderedCollection
		collect: [ :key | key -> (self renderValue: (self argumentsDict at: key)) ]
]

{ #category : 'private' }
ChatPharoToolConfirmationPresenter >> closeWindow [
	"Close the modal. `askOkToClose` already returns true, so just delete."

	self window ifNotNil: [ :w | w close ]
]

{ #category : 'actions' }
ChatPharoToolConfirmationPresenter >> connectPresenters [

	allowButton action: [ self accept ].
	alwaysButton action: [ self acceptAlways ].
	denyButton action: [ self reject ].
	argumentsTable whenSelectionChangedDo: [ :selection |
		selection selectedItem ifNotNil: [ :row | self showFullValueOf: row key ] ].
	self selectLongestArgument
]

{ #category : 'accessing' }
ChatPharoToolConfirmationPresenter >> decision [

	^ decision
]

{ #category : 'layout' }
ChatPharoToolConfirmationPresenter >> defaultLayout [

	^ SpBoxLayout newTopToBottom
		  spacing: 10;
		  borderWidth: 20;
		  add: headlineLabel expand: false;
		  add: toolNameLabel expand: false;
		  add: descriptionText expand: false;
		  add: 'Arguments' expand: false;
		  add: argumentsTable withConstraints: [ :c | c height: 130 ];
		  add: fullValueLabel expand: false;
		  add: fullValueText;
		  add: reasonInput expand: false;
		  add: (SpBoxLayout newLeftToRight
				   spacing: 10;
				   addLast: denyButton expand: false;
				   addLast: alwaysButton expand: false;
				   addLast: allowButton expand: false;
				   yourself)
		  expand: false;
		  yourself
]

{ #category : 'private' }
ChatPharoToolConfirmationPresenter >> fullTextOf: aValue [
	"aValue as it will be used, never clipped: nobody can approve code they cannot see."

	aValue isNil ifTrue: [ ^ '(none)' ].
	aValue isString ifTrue: [ ^ aValue asString withInternalLineEndings ].
	(aValue isCollection and: [ aValue isDictionary not ]) ifTrue: [
		^ String cr join: (aValue asArray collect: [ :each | self fullTextOf: each ]) ].
	aValue isDictionary ifTrue: [
		^ String cr join: (aValue associations collect: [ :each | each key asString , ': ' , (self fullTextOf: each value) ]) ].
	^ aValue printString
]

{ #category : 'initialization' }
ChatPharoToolConfirmationPresenter >> initialize [

	super initialize.
	decision := nil
]

{ #category : 'initialization' }
ChatPharoToolConfirmationPresenter >> initializePresenters [

	super initializePresenters.

	headlineLabel := self newLabel
		label: self actionLabel;
		yourself.

	toolNameLabel := self newLabel
		label: 'tool: ', (toolName ifNil: [ '' ]);
		yourself.

	descriptionText := self newText
		text: (summaryString ifNil: [
			'ChatPharo wants to modify your image. Review the arguments below before authorising this call.' ]);
		beNotEditable;
		yourself.

	argumentsTable := self newTable
		addColumn: (SpStringTableColumn title: 'Argument' evaluated: [ :assoc | assoc key asString ]);
		addColumn: (SpStringTableColumn title: 'Value' evaluated: [ :assoc | assoc value ]);
		items: self argumentsRows;
		yourself.

	fullValueLabel := self newLabel.
	fullValueText := self newText
		                 beNotEditable;
		                 yourself.

	allowButton := self newButton
		label: 'Allow';
		icon: (self iconNamed: #smallOk);
		yourself.

	alwaysButton := self newButton
		label: 'Always Allow';
		icon: (self iconNamed: #glamorousSpawn);
		yourself.

	denyButton := self newButton
		label: 'Deny';
		icon: (self iconNamed: #smallCancel);
		yourself.
	reasonInput := self newTextInput
		placeholder: 'If you deny: why, or what should ChatPharo do instead? (optional)';
		help: 'Your reason is sent to the model with the refusal, so it can change its approach instead of guessing.';
		yourself
]

{ #category : 'initialization' }
ChatPharoToolConfirmationPresenter >> initializeWindow: aWindowPresenter [

	super initializeWindow: aWindowPresenter.
	aWindowPresenter
		title: 'ChatPharo · Confirm ' , self actionLabel;
		initialExtent: 720 @ 640;
		centered
]

{ #category : 'opening' }
ChatPharoToolConfirmationPresenter >> openModalDialog [
	"Open the dialog modally and wait until the user has picked a button.
	 If the user closes the window without picking, we treat it as Deny."

	self openModal.
	decision ifNil: [
		ChatPharoLogger logFrontend: 'ToolConfirmation: window closed without decision' details: (Dictionary new
				at: 'tool' put: (toolName ifNil: [ '?' ]);
				yourself).
		decision := ChatPharoToolConfirmationDecision
			denyWithReason: 'The user closed the confirmation dialog without deciding.' ]
]

{ #category : 'actions' }
ChatPharoToolConfirmationPresenter >> reject [

	decision := ChatPharoToolConfirmationDecision denyBecause: self typedReason.
	ChatPharoLogger logFrontend: 'ToolConfirmation: Deny clicked' details: (Dictionary new
			 at: 'tool' put: (toolName ifNil: [ '?' ]);
			 at: 'decision' put: 'deny';
			 at: 'reason' put: decision reason;
			 yourself).
	self closeWindow
]

{ #category : 'private' }
ChatPharoToolConfirmationPresenter >> renderValue: aValue [
	"Render an argument value as a single (possibly long) String so that
	 the Spec table cell can display it. Long values are clipped to keep
	 the table legible; the whole value is shown under it, see #showFullValueOf:."

	| limit text |
	aValue isNil ifTrue: [ ^ '(none)' ].
	aValue isString ifTrue: [
		limit := 400.
		text := aValue copyReplaceAll: String cr with: ' / '.
		text := text copyReplaceAll: String lf with: ' / '.
		text size > limit ifTrue: [
			^ (text copyFrom: 1 to: limit) , ' … (' , aValue size asString , ' chars)' ].
		^ text ].
	(aValue isKindOf: Collection) ifTrue: [
		^ '[' , (', ' join: (aValue collect: [ :e | self renderValue: e ])) , ']' ].
	^ aValue printString
]

{ #category : 'private' }
ChatPharoToolConfirmationPresenter >> selectLongestArgument [
	"The argument worth reading first, usually the source code."

	| rows sizes |
	rows := self argumentsRows.
	rows ifEmpty: [ ^ self ].
	sizes := rows collect: [ :row | (self fullTextOf: (self argumentsDict at: row key)) size ].
	argumentsTable selectIndex: (sizes indexOf: sizes max).
	self showFullValueOf: (rows at: (sizes indexOf: sizes max)) key
]

{ #category : 'private' }
ChatPharoToolConfirmationPresenter >> showFullValueOf: aKey [

	fullValueLabel label: 'Full value of ' , aKey asString.
	fullValueText text: (self fullTextOf: (self argumentsDict at: aKey ifAbsent: [ nil ]))
]

{ #category : 'accessing' }
ChatPharoToolConfirmationPresenter >> summaryString [

	^ summaryString
]

{ #category : 'accessing' }
ChatPharoToolConfirmationPresenter >> summaryString: aString [

		summaryString := aString.
	descriptionText ifNotNil: [
		descriptionText text: (summaryString ifNil: [
			'ChatPharo wants to modify your image. Review the arguments below before authorising this call.' ]) ]
]

{ #category : 'accessing' }
ChatPharoToolConfirmationPresenter >> toolName [

	^ toolName
]

{ #category : 'accessing' }
ChatPharoToolConfirmationPresenter >> toolName: aString [

	
	toolName := aString.
	toolNameLabel ifNotNil: [ toolNameLabel label: 'tool: ', (toolName ifNil: [ '' ]) ]
]

{ #category : 'private' }
ChatPharoToolConfirmationPresenter >> typedReason [

	^ (reasonInput text ifNil: [ '' ]) asString trimBoth
]
