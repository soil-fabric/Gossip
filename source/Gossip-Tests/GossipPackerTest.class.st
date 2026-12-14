"
What a packer counts against what STON writes. The size of a message is the sum of the sizes of its parts, and the claim of this class is that the sum is the length of the text: for every kind of plain value, for every way of nesting them, and for every datagram the scuttlebutt protocol puts on the wire.
"
Class {
	#name : 'GossipPackerTest',
	#superclass : 'TestCase',
	#category : 'Gossip-Tests',
	#package : 'Gossip-Tests'
}

{ #category : 'private' }
GossipPackerTest >> aDictionary [
	"A new one each time: an object that is in a message twice is not written twice."

	^ Dictionary new
		  at: 'k' put: 1;
		  at: 'list' put: { 1. 2. 'three'. nil };
		  yourself
]

{ #category : 'private' }
GossipPackerTest >> escapingString [
	"Every character STON writes as something else than itself, and some it writes as it is: a quote, a backslash, the control characters, a character above 127 and two above 255."

	| stream |
	stream := String new writeStream.
	stream
		nextPutAll: 'it''s a \ "quoted" ';
		nextPut: Character tab;
		nextPut: Character cr;
		nextPut: Character lf;
		nextPut: (Character value: 0);
		nextPut: (Character value: 8);
		nextPut: (Character value: 12);
		nextPut: (Character value: 127);
		nextPut: (Character value: 233);
		nextPut: (Character value: 8364);
		nextPut: (Character value: 128512).
	^ stream contents
]

{ #category : 'private' }
GossipPackerTest >> plainValues [
	"One of every kind, and the kinds inside each other, each object once."

	^ {
		  nil.
		  true.
		  false.
		  0.
		  7.
		  -7.
		  1234567890123.
		  123456789012345678901234567890.
		  ''.
		  'a'.
		  'it''s'.
		  self escapingString.
		  (String new: 300 withAll: $x).
		  Array new.
		  { 1 }.
		  { 1. 2. 3 }.
		  { nil. true. 'x'. Array new. { Array new. { 1 } } }.
		  Dictionary new.
		  self aDictionary.
		  (Dictionary new
			   at: 1 put: nil;
			   at: 2 put: 'x';
			   at: 'key' put: self aDictionary;
			   yourself).
		  { self aDictionary. Dictionary new. { self aDictionary } }.
		  (Dictionary new
			   at: self escapingString put: self escapingString;
			   yourself) }
]

{ #category : 'tests' }
GossipPackerTest >> testALimitBelowTheBudgetKeepsTheMessageBelowIt [

	| packer |
	packer := GossipPacker budget: 1000 head: { 2. 'alpha' } parts: 1 tail: #(  ).
	[ packer add: '0123456789' to: 1 limit: 100 ] whileTrue.
	self assert: packer size <= 100.
	self assert: packer size > 85.
	self assert: (packer add: 'x' to: 1) equals: true
]

{ #category : 'tests' }
GossipPackerTest >> testAMessageIsAsLargeAsItsPackerSaysAtEveryStep [

	| packer digest |
	packer := GossipPacker
		          budget: 400
		          head: { 2. 'alpha'. 'syn'. '10.0.0.1:4001' }
		          parts: 1
		          tail: { 9 }.
	self assert: packer size equals: (STON toString: packer message) size.
	1 to: 20 do: [ :each |
		digest := { '10.0.0.' , each printString , ':4001'. 1765700000000 + each. each * 100. each. 0 }.
		(packer add: digest to: 1) ifTrue: [
			self assert: packer size equals: (STON toString: packer message) size ] ].
	self assert: (packer partAt: 1) size > 1.
	self assert: (packer partAt: 1) size < 20.
	self assert: packer size <= 400
]

{ #category : 'tests' }
GossipPackerTest >> testAMessageWithSeveralPartsIsCountedPartByPart [

	| packer |
	packer := GossipPacker
		          budget: 500
		          head: { 2. 'alpha'. 'ack'. nil }
		          parts: 2
		          tail: #(  ).
	self assert: packer size equals: (STON toString: packer message) size.
	packer add: { 'a'. 1. 2. 3. 0 } to: 1.
	packer add: { 'b'. 1. 2. 3. 0 } to: 1.
	packer add: { 'c'. 1. 2. 3. 4. 0. { { 'k'. 1. 'v' } } } to: 2.
	self assert: packer size equals: (STON toString: packer message) size.
	self assert: packer message size equals: 6.
	self assert: (packer partAt: 1) size equals: 2.
	self assert: (packer partAt: 2) size equals: 1
]

{ #category : 'tests' }
GossipPackerTest >> testAMessageWithoutPartsHeadOrTailIsTwoBrackets [

	| packer |
	packer := GossipPacker budget: 10 head: #(  ) parts: 0 tail: #(  ).
	self assert: packer size equals: 2.
	self assert: packer message equals: #(  )
]

{ #category : 'tests' }
GossipPackerTest >> testAValueThatIsWrittenUnderTwoKeysIsNotWrittenAsAReference [
	"The one object under two keys would be [..],@n the second time, and the count would be too large; a member holds every value as a tree of its own."

	| network shared |
	network := GossipLoopbackNetwork clusterOf: 3 protocol: #scuttlebutt.
	shared := self aDictionary.
	network gossipers first stateAt: 'one' put: shared.
	network gossipers first stateAt: 'two' put: shared.
	network gossipers first stateAt: 'three' put: { shared. shared }.
	network roundsTimes: 10.
	network datagrams do: [ :each |
		self deny: (each third includesSubstring: '@').
		self
			assert: (GossipPacker sizeOf: (STON fromString: each third))
			equals: each third size ].
	self
		deny: (network gossipers first stateAt: 'one') == (network gossipers first stateAt: 'two')
]

{ #category : 'tests' }
GossipPackerTest >> testAnArrayThatIsInAMessageTwiceIsWrittenAsAReference [
	"Why a member holds its values as trees: this is what the count does not know."

	| array |
	array := { 1. 2 }.
	self assert: (STON toString: { array. array }) equals: '[[1,2],@2]'.
	self deny: (GossipPacker sizeOf: { array. array }) equals: (STON toString: { array. array }) size.
	self
		assert: (GossipPacker sizeOf: { array. array copy })
		equals: (STON toString: { array. array copy }) size
]

{ #category : 'tests' }
GossipPackerTest >> testAnItemIsTakenExactlyWhenItFits [

	| exact item |
	item := 'abcdef'.
	exact := (GossipPacker budget: 1000 head: { 2 } parts: 1 tail: #(  )) size
	         + (GossipPacker sizeOf: item).
	self
		assert:
			((GossipPacker budget: exact head: { 2 } parts: 1 tail: #(  ))
				 add: item
				 to: 1)
		equals: true.
	self
		assert:
			((GossipPacker budget: exact - 1 head: { 2 } parts: 1 tail: #(  ))
				 add: item
				 to: 1)
		equals: false
]

{ #category : 'tests' }
GossipPackerTest >> testAnItemThatDoesNotFitLeavesThePackerAsItWas [

	| packer before |
	packer := GossipPacker budget: 30 head: { 2. 'alpha' } parts: 1 tail: #(  ).
	packer add: 'abc' to: 1.
	before := packer message.
	self deny: (packer add: (String new: 40 withAll: $x) to: 1).
	self assert: packer message equals: before.
	self assert: packer size equals: (STON toString: before) size
]

{ #category : 'tests' }
GossipPackerTest >> testEveryDatagramTheProtocolBuildsIsCountedExactly [

	| network checked |
	network := GossipLoopbackNetwork clusterOf: 5 protocol: #scuttlebutt.
	network gossipers first stateAt: 'text' put: self escapingString.
	network gossipers last stateAt: 'map' put: (Dictionary new
			 at: 'list' put: { nil. true. 3. 'it''s'. #(  ) };
			 yourself).
	network roundsTimes: 10.
	network gossipers second stateAt: 'busy' put: 9.
	network roundsTimes: 10.
	checked := Dictionary new.
	network datagrams do: [ :each |
		self
			assert: (GossipPacker sizeOf: (STON fromString: each third))
			equals: each third size.
		checked at: each first put: true ].
	self assert: checked keys asSortedCollection asArray equals: #( ack ack2 syn )
]

{ #category : 'tests' }
GossipPackerTest >> testTheSizeOfADictionaryIsTheSizeOfItsKeysAndValues [

	| dictionary |
	self assert: (GossipPacker sizeOf: Dictionary new) equals: 2.
	dictionary := Dictionary new
		              at: 'a' put: 1;
		              yourself.
	self assert: (GossipPacker sizeOf: dictionary) equals: 2 + 3 + 1 + 1.
	dictionary at: 'bb' put: #( 1 2 ).
	self
		assert: (GossipPacker sizeOf: dictionary)
		equals: 2 + (3 + 1 + 1) + 1 + (4 + 1 + 5)
]

{ #category : 'tests' }
GossipPackerTest >> testTheSizeOfAStringIsTheLengthOfItsTextForEveryCharacter [
	"Counted without writing for the printable ones and written for the rest: either way what the writer makes, alone and among others, for every character up to beyond Latin-1."

	0 to: 300 do: [ :code | | string |
		string := String
			          with: $a
			          with: (Character value: code)
			          with: $z.
		self
			assert: (GossipPacker sizeOf: string)
			equals: (STON toString: string) size.
		self
			assert: (GossipPacker sizeOf: (String with: (Character value: code)))
			equals: (STON toString: (String with: (Character value: code))) size ].
	self
		assert: (GossipPacker sizeOf: (WideString with: (Character value: 8364)))
		equals: (STON toString: (WideString with: (Character value: 8364))) size.
	self
		assert: (GossipPacker sizeOf: 'it''s a \ back')
		equals: (STON toString: 'it''s a \ back') size
]

{ #category : 'tests' }
GossipPackerTest >> testTheSizeOfAnArrayIsTheSizeOfItsElementsAndTheirCommas [

	self assert: (GossipPacker sizeOf: #(  )) equals: 2.
	self assert: (GossipPacker sizeOf: #( 1 )) equals: 3.
	self assert: (GossipPacker sizeOf: #( 1 22 ))
		equals: 2 + 1 + 2 + 1.
	self
		assert: (GossipPacker sizeOf: { 'ab'. nil. #(  ) })
		equals: 2 + 4 + 3 + 2 + 2
]

{ #category : 'tests' }
GossipPackerTest >> testTheSizeOfAnIntegerIsTheLengthOfItsTextAtEveryEdge [

	#( 0 1 9 10 11 99 100 999 1000 99999 100000 1073741823 1073741824 4611686018427387903 4611686018427387904 )
		do: [ :each |
			self
				assert: (GossipPacker sizeOf: each)
				equals: (STON toString: each) size.
			self
				assert: (GossipPacker sizeOf: each negated)
				equals: (STON toString: each negated) size ]
]

{ #category : 'tests' }
GossipPackerTest >> testTheSizeOfEveryPlainValueIsTheLengthOfItsText [

	self plainValues do: [ :each |
		self
			assert: (GossipPacker sizeOf: each)
			equals: (STON toString: each) size ]
]
