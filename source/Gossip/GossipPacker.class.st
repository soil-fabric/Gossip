"
What fits in a datagram, counted exactly. A message of the scuttlebutt protocol is plain data, an Array, and its text is what STON makes of it; the text of an Array is two brackets, the text of its elements and a comma between each two, and that of a Dictionary the same with the text of a key, a colon and the text of a value for each element. Nothing else is in it, so the length of the text of any message is the sum of the lengths of its parts, and a packer keeps that sum while a message is put together and answers whether one more part fits, without ever writing the message out. Only a value that is no Array and no Dictionary is written out (GossipPacker class>>sizeOf:), once, because an escaped string or a number has a length of its own.

A message is a packer's head (what comes first and is fixed), a number of parts that fill (each an Array: the digests, the node deltas), and a tail (what is fixed and comes last). The size is the number of characters of the text; for what a protocol writes it is the number of bytes, since the plain data of a cluster is ASCII. A character above that would count once and travel as more, and nothing refuses it here.

The budget is the largest size a message may have. #add:to: puts an item in a part if the message stays within it, and #add:to:limit: within a smaller size, which is how the requests of an ack are kept to part of the datagram.
"
Class {
	#name : 'GossipPacker',
	#superclass : 'Object',
	#instVars : [
		'budget',
		'head',
		'parts',
		'tail',
		'size'
	],
	#category : 'Gossip',
	#package : 'Gossip'
}

{ #category : 'instance creation' }
GossipPacker class >> budget: anInteger head: anArray parts: aCount tail: anotherArray [
	"A message that starts with the elements of the head, has that many empty parts after them and the elements of the tail at the end."

	^ self new
		  setBudget: anInteger
		  head: anArray
		  parts: aCount
		  tail: anotherArray;
		  yourself
]

{ #category : 'measuring' }
GossipPacker class >> sizeOf: aPlainValue [
	"The length of the text STON makes of that value: a String, an Integer, a Boolean, nil, an Array or a Dictionary of these. The leaves that are met all the time are counted without writing them: nil, a Boolean, a SmallInteger by its digits and a String of plain printable characters by its length and two quotes. Anything else is written out, which is also the answer for every character that STON escapes; the tests set the arithmetic against the writer."

	| total class |
	class := aPlainValue class.
	class == Array ifTrue: [
		total := 2 + (aPlainValue size - 1 max: 0).
		1 to: aPlainValue size do: [ :index |
			total := total + (self sizeOf: (aPlainValue at: index)) ].
		^ total ].
	class == SmallInteger ifTrue: [
		^ aPlainValue < 0
			  ifTrue: [ 1 + (aPlainValue negated numberOfDigitsInBase: 10) ]
			  ifFalse: [ aPlainValue numberOfDigitsInBase: 10 ] ].
	class == ByteString ifTrue: [ ^ self sizeOfString: aPlainValue ].
	aPlainValue isNil ifTrue: [ ^ 3 ].
	aPlainValue == true ifTrue: [ ^ 4 ].
	aPlainValue == false ifTrue: [ ^ 5 ].
	class == Dictionary ifTrue: [
		total := 2 + (aPlainValue size - 1 max: 0).
		aPlainValue keysAndValuesDo: [ :key :value |
			total := total + (self sizeOf: key) + 1 + (self sizeOf: value) ].
		^ total ].
	^ (STON toString: aPlainValue) size
]

{ #category : 'measuring' }
GossipPacker class >> sizeOfString: aString [
	"Two quotes and a character each, if every character is printable ASCII that STON writes as it is - that is, neither the quote nor the backslash; a string with any other is written out."

	1 to: aString size do: [ :index | | code |
		code := (aString at: index) asInteger.
		(code < 32 or: [ code > 126 or: [ code = 39 or: [ code = 92 ] ] ])
			ifTrue: [ ^ (STON toString: aString) size ] ].
	^ aString size + 2
]

{ #category : 'adding' }
GossipPacker >> add: anItem to: aPartIndex [
	"Answers whether it fitted. What does not is not added."

	^ self add: anItem to: aPartIndex limit: budget
]

{ #category : 'adding' }
GossipPacker >> add: anItem to: aPartIndex limit: aSize [
	"Put the item at the end of that part if the message is then no larger than that size. Answers whether it was."

	| part added |
	part := parts at: aPartIndex.
	added := (self class sizeOf: anItem) + (part isEmpty
		          ifTrue: [ 0 ]
		          ifFalse: [ 1 ]).
	size + added > aSize ifTrue: [ ^ false ].
	part add: anItem.
	size := size + added.
	^ true
]

{ #category : 'adding' }
GossipPacker >> addDeltaOf: aMemberState after: aVersion to: aPartIndex [
	"The node delta of a member for a reader that stands at that version, as much of it as fits the budget, in the part with that index. The entries go in ascending order of their version; the delta ends at the last one that fits, and its maxVersion is the version of that entry, so that what is missing is the newest end and never a piece in the middle. A delta that has all of them has the maxVersion of the member. The maxVersion has digits that the size depends on, which is why every length is counted with the maxVersion that delta would have if it ended there.

Answers whether a delta was added. It is not when the first entry does not fit: the member is left out of this datagram and the caller goes on with the next one. A member that has no entry to give is added if its head fits."

	| entries part comma remaining count entriesSize fitting fittingMax total next |
	entries := aMemberState entriesAfter: aVersion.
	part := parts at: aPartIndex.
	comma := part isEmpty
		         ifTrue: [ 0 ]
		         ifFalse: [ 1 ].
	remaining := budget - size - comma.
	count := entries size.
	fitting := 0.
	fittingMax := aMemberState maxVersion.
	entriesSize := 0.
	total := self
		         sizeOfDeltaHeadOf: aMemberState
		         after: aVersion
		         upTo: fittingMax.
	count = 0 ifTrue: [
		total > remaining ifTrue: [ ^ false ] ].
	next := 1.
	[ next <= count ] whileTrue: [ | entry max candidate |
		entry := entries at: next.
		entriesSize := entriesSize + (self class sizeOf: entry) + (next = 1
			                ifTrue: [ 0 ]
			                ifFalse: [ 1 ]).
		max := next = count
			       ifTrue: [ aMemberState maxVersion ]
			       ifFalse: [ entry at: 2 ].
		candidate := (self
			              sizeOfDeltaHeadOf: aMemberState
			              after: aVersion
			              upTo: max) + entriesSize.
		candidate > remaining
			ifTrue: [ next := count + 1 ]
			ifFalse: [
				fitting := next.
				fittingMax := max.
				total := candidate.
				next := next + 1 ] ].
	(count > 0 and: [ fitting = 0 ]) ifTrue: [ ^ false ].
	part add: {
			aMemberState address.
			aMemberState generation.
			aMemberState heartbeat.
			aVersion.
			fittingMax.
			aMemberState lastGcVersion.
			(entries first: fitting) }.
	size := size + total + comma.
	^ true
]

{ #category : 'accessing' }
GossipPacker >> budget [

	^ budget
]

{ #category : 'accessing' }
GossipPacker >> message [
	"The message as it is now: the head, the parts as Arrays, the tail."

	^ head , (parts collect: [ :each | each asArray ]) , tail
]

{ #category : 'accessing' }
GossipPacker >> partAt: anIndex [

	^ (parts at: anIndex) asArray
]

{ #category : 'accessing' }
GossipPacker >> remaining [
	"How many characters the message may still grow by."

	^ budget - size
]

{ #category : 'initialization' }
GossipPacker >> setBudget: anInteger head: anArray parts: aCount tail: anotherArray [
	"The size of the message with every part empty: its two brackets, the commas between its elements and what each fixed element and each empty part takes."

	| elements |
	budget := anInteger.
	head := anArray.
	tail := anotherArray.
	parts := (1 to: aCount) collect: [ :each | OrderedCollection new ].
	elements := head size + aCount + tail size.
	size := 2 + (elements - 1 max: 0) + (aCount * 2).
	head do: [ :each | size := size + (self class sizeOf: each) ].
	tail do: [ :each | size := size + (self class sizeOf: each) ]
]

{ #category : 'accessing' }
GossipPacker >> size [
	"The length of the text of the message as it is now."

	^ size
]

{ #category : 'measuring' }
GossipPacker >> sizeOfDeltaHeadOf: aMemberState after: aVersion upTo: aMaxVersion [
	"The size of a node delta of that member with no entries, whose range ends at that version: everything of it but the entries."

	^ self class sizeOf: {
			  aMemberState address.
			  aMemberState generation.
			  aMemberState heartbeat.
			  aVersion.
			  aMaxVersion.
			  aMemberState lastGcVersion.
			  Array new }
]
