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
	"The length of the text STON makes of that value: a String, an Integer, a Boolean, nil, an Array or a Dictionary of these."

	| total |
	aPlainValue class == Array ifTrue: [
		total := 2 + (aPlainValue size - 1 max: 0).
		aPlainValue do: [ :each | total := total + (self sizeOf: each) ].
		^ total ].
	aPlainValue class == Dictionary ifTrue: [
		total := 2 + (aPlainValue size - 1 max: 0).
		aPlainValue keysAndValuesDo: [ :key :value |
			total := total + (self sizeOf: key) + 1 + (self sizeOf: value) ].
		^ total ].
	^ (STON toString: aPlainValue) size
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
