"
The answer of a table to the digests of the other side, within the budget of a datagram: in what order the deltas are packed, which requests are made and how many, what is left out, and what the corrected rule for starting a copy over does on both sides, with the lastGcVersion raised by hand since nothing clears anything away yet.

The members that the answering table holds are made by hand (GossipMemberTable>>recordMember:values:seenAt:), the digests of the other side are written out, and the order of a draw is fixed by giving the gossiper a Random with a seed.
"
Class {
	#name : 'GossipBoundedAnswerTest',
	#superclass : 'TestCase',
	#instVars : [
		'gossiper',
		'table'
	],
	#category : 'Gossip-Tests',
	#package : 'Gossip-Tests'
}

{ #category : 'private' }
GossipBoundedAnswerTest >> ackPackerOfBudget: anInteger [

	^ GossipPacker
		  budget: anInteger
		  head: { 2. 'alpha'. 'ack'. '10.0.0.1:4001' }
		  parts: 2
		  tail: #(  )
]

{ #category : 'private' }
GossipBoundedAnswerTest >> addMember: anAddress keys: aCount [
	"A member of generation 0 with that many small entries."

	| values |
	values := OrderedDictionary new.
	1 to: aCount do: [ :each |
		values at: 'key.' , each printString put: 'v' , each printString ].
	table recordMember: anAddress values: values seenAt: nil
]

{ #category : 'private' }
GossipBoundedAnswerTest >> deltaFor: aDigest [
	"The delta that the table owes for that one digest, or nil."

	^ (table answerAckDigests: { aDigest }) ifEmpty: [ nil ] ifNotEmpty: #first
]

{ #category : 'private' }
GossipBoundedAnswerTest >> deltasPackedFor: aCollectionOfDigests [

	| packer |
	packer := self ackPackerOfBudget: 5000.
	table packAnswerToSynDigests: aCollectionOfDigests complete: true with: packer.
	^ (packer partAt: 2) collect: #first
]

{ #category : 'private' }
GossipBoundedAnswerTest >> digestOf: anAddress version: aVersion mark: aMark [
	"What a table that holds that member in generation 0 says about it."

	^ { anAddress. 0. 0. aVersion. aMark }
]

{ #category : 'private' }
GossipBoundedAnswerTest >> memberAt: anAddress of: aTable [

	^ aTable memberAt: anAddress ifAbsent: [ nil ]
]

{ #category : 'running' }
GossipBoundedAnswerTest >> setUp [

	super setUp.
	gossiper := TestGossiper new
		            address: #[ 10 0 0 1 ];
		            port: 4001;
		            protocolName: #scuttlebutt;
		            cluster: 'alpha';
		            random: (Random seed: 1);
		            yourself.
	table := GossipMemberTable for: gossiper
]

{ #category : 'tests' }
GossipBoundedAnswerTest >> testACopyThatStartedOverIsNotStartedOverByThePiecesAfterTheFirst [
	"A member with a mark at 20 and forty entries of thirty characters, a copy that has an old piece of it, and datagrams of 600 bytes: the first piece starts the copy over and takes the mark, the others continue from where the copy stands, and the copy ends up level."

	| source copy rounds firsts packer |
	source := GossipMemberTable for: gossiper.
	copy := GossipMemberTable for: (TestGossiper new
			         address: #[ 10 0 0 2 ];
			         port: 4002;
			         protocolName: #scuttlebutt;
			         cluster: 'alpha';
			         yourself).
	table := source.
	1 to: 40 do: [ :each |
		source
			recordMember: '10.0.0.7:4007'
			values: (Dictionary new
					 at: 'key.' , each printString put: (String new: 30 withAll: $v);
					 yourself)
			seenAt: nil ].
	(source memberAt: '10.0.0.7:4007' ifAbsent: [ nil ]) raiseLastGcVersionTo: 20.
	copy
		recordMember: '10.0.0.7:4007'
		values: (Dictionary new
				 at: 'old.1' put: 'gone';
				 at: 'old.2' put: 'gone';
				 yourself)
		seenAt: nil.
	rounds := 0.
	firsts := OrderedCollection new.
	[ (self memberAt: '10.0.0.7:4007' of: copy) maxVersion < 40 and: [ rounds < 30 ] ]
		whileTrue: [
			rounds := rounds + 1.
			packer := self ackPackerOfBudget: 600.
			source packAnswerToSynDigests: copy digests complete: true with: packer.
			firsts add: ((packer partAt: 2) collect: [ :each | each at: 4 ]).
			self assert: packer size <= 600.
			copy applyDeltas: (packer partAt: 2) ].
	self assert: (self memberAt: '10.0.0.7:4007' of: copy) maxVersion equals: 40.
	self assert: (self memberAt: '10.0.0.7:4007' of: copy) lastGcVersion equals: 20.
	self assert: rounds > 3.
	self assert: firsts first equals: #( 0 ).
	firsts allButFirst do: [ :each | self assert: each first > 0 ].
	self
		assert: ((self memberAt: '10.0.0.7:4007' of: copy)
				 valueOfKey: 'old.1'
				 ifAbsent: [ #gone ])
		equals: #gone.
	self
		assert: ((self memberAt: '10.0.0.7:4007' of: copy)
				 valueOfKey: 'key.40'
				 ifAbsent: [ nil ])
		equals: (String new: 30 withAll: $v)
]

{ #category : 'tests' }
GossipBoundedAnswerTest >> testADeltaFromTheStartWithAMarkAboveTheCopyReplacesIt [

	| member |
	self addMember: '10.0.0.7:4007' keys: 3.
	member := self memberAt: '10.0.0.7:4007' of: table.
	table applyDeltas: { {
			'10.0.0.7:4007'. 0. 1. 0. 12. 10.
			{ { 'key.7'. 7. 'x' }. { 'key.12'. 12. 'y' } } } }.
	self assert: member maxVersion equals: 12.
	self assert: member lastGcVersion equals: 10.
	self assert: (member valueOfKey: 'key.1' ifAbsent: [ #gone ]) equals: #gone.
	self assert: (member valueOfKey: 'key.12' ifAbsent: [ nil ]) equals: 'y'
]

{ #category : 'tests' }
GossipBoundedAnswerTest >> testADeltaThatDoesNotStartAtTheStartButHasAMarkAboveTheCopyIsDropped [

	| member |
	self addMember: '10.0.0.7:4007' keys: 3.
	member := self memberAt: '10.0.0.7:4007' of: table.
	table applyDeltas: { {
			'10.0.0.7:4007'. 0. 1. 3. 12. 10.
			{ { 'key.12'. 12. 'y' } } } }.
	self assert: member maxVersion equals: 3.
	self assert: member lastGcVersion equals: 0.
	self assert: (member valueOfKey: 'key.1' ifAbsent: [ #gone ]) equals: 'v1'.
	self assert: (member valueOfKey: 'key.12' ifAbsent: [ #gone ]) equals: #gone
]

{ #category : 'tests' }
GossipBoundedAnswerTest >> testADeltaWithAMarkThatTheCopyHasPassedIsAppliedAndTheMarkTakenOver [
	"The copy is at 12 and has seen everything up to the mark, so there is nothing to start over; a rule that dropped this delta would leave the copy where it is for ever, since it asks again with the same digest."

	| member |
	self addMember: '10.0.0.7:4007' keys: 12.
	member := self memberAt: '10.0.0.7:4007' of: table.
	table applyDeltas: { {
			'10.0.0.7:4007'. 0. 1. 12. 14. 10.
			{ { 'key.14'. 14. 'z' } } } }.
	self assert: member maxVersion equals: 14.
	self assert: member lastGcVersion equals: 10.
	self assert: (member valueOfKey: 'key.1' ifAbsent: [ #gone ]) equals: 'v1'.
	self assert: (member valueOfKey: 'key.14' ifAbsent: [ nil ]) equals: 'z'
]

{ #category : 'tests' }
GossipBoundedAnswerTest >> testADeltaWithTheMarkTheCopyAlreadyHasContinuesTheCopy [

	| member |
	self addMember: '10.0.0.7:4007' keys: 7.
	member := self memberAt: '10.0.0.7:4007' of: table.
	member raiseLastGcVersionTo: 10.
	table applyDeltas: { {
			'10.0.0.7:4007'. 0. 1. 7. 12. 10.
			{ { 'key.12'. 12. 'y' } } } }.
	self assert: member maxVersion equals: 12.
	self assert: (member valueOfKey: 'key.7' ifAbsent: [ #gone ]) equals: 'v7'.
	self assert: (member valueOfKey: 'key.12' ifAbsent: [ nil ]) equals: 'y'
]

{ #category : 'tests' }
GossipBoundedAnswerTest >> testAMemberWhoseFirstEntryDoesNotFitDoesNotHoldUpTheOthers [
	"Three members that the other side does not know, ordered by how much it lacks: six entries, three entries of which the first has 700 characters, two entries. The datagram takes the first and the last and leaves the middle one out, where chitchat would have stopped."

	| packer values |
	self addMember: '10.0.0.3:4003' keys: 6.
	values := OrderedDictionary new.
	values at: 'first' put: (String new: 700 withAll: $x).
	values at: 'second' put: 'y'.
	values at: 'third' put: 'z'.
	table
		recordMember: '10.0.0.4:4004'
		values: values
		seenAt: nil.
	self addMember: '10.0.0.5:4005' keys: 2.
	packer := self ackPackerOfBudget: 800.
	table packAnswerToSynDigests: #(  ) complete: true with: packer.
	self
		assert: ((packer partAt: 2) collect: #first)
		equals: #( '10.0.0.3:4003' '10.0.0.5:4005' ).
	self assert: packer size <= 800
]

{ #category : 'tests' }
GossipBoundedAnswerTest >> testMembersThatAreAlikeAreInAnOrderThatTheDrawDecides [

	| orders |
	self addMember: '10.0.0.5:4005' keys: 3.
	self addMember: '10.0.0.6:4006' keys: 3.
	orders := (1 to: 20) collect: [ :seed | | packer |
		          gossiper random: (Random seed: seed).
		          packer := self ackPackerOfBudget: 5000.
		          table packAnswerToSynDigests: #(  ) complete: true with: packer.
		          (packer partAt: 2) collect: #first ].
	self assert: orders asSet size equals: 2.
	gossiper random: (Random seed: 3).
	self
		assert: (self deltasPackedFor: #(  ))
		equals: (orders at: 3).
	gossiper random: (Random seed: 3).
	self
		assert: (self deltasPackedFor: #(  ))
		equals: (orders at: 3)
]

{ #category : 'tests' }
GossipBoundedAnswerTest >> testMembersTheOtherSideDoesNotKnowComeFirstThenTheOneWithMostMissing [

	| packer order |
	self addMember: '10.0.0.3:4003' keys: 1.
	self addMember: '10.0.0.4:4004' keys: 5.
	self addMember: '10.0.0.5:4005' keys: 3.
	self addMember: '10.0.0.6:4006' keys: 3.
	packer := self ackPackerOfBudget: 5000.
	table
		packAnswerToSynDigests: {
				(self digestOf: '10.0.0.4:4004' version: 0 mark: 0).
				(self digestOf: '10.0.0.5:4005' version: 0 mark: 0).
				(self digestOf: '10.0.0.6:4006' version: 0 mark: 0) }
		complete: true
		with: packer.
	order := (packer partAt: 2) collect: #first.
	self assert: order first equals: '10.0.0.3:4003'.
	self assert: (order at: 2) equals: '10.0.0.4:4004'.
	self assert: order allButFirst allButFirst asSet equals: #( '10.0.0.5:4005' '10.0.0.6:4006' ) asSet
]

{ #category : 'tests' }
GossipBoundedAnswerTest >> testRequestsMayTakeTheWholeBudgetWhenNothingIsOwed [

	| packer digests |
	digests := (1 to: 30) collect: [ :each |
		           { '10.0.1.' , each printString , ':4001'. 1. 5. 5. 0 } ].
	packer := self ackPackerOfBudget: 600.
	table packAnswerToSynDigests: digests complete: true with: packer.
	self assert: packer size > 500.
	self assert: packer size <= 600.
	self assert: (packer partAt: 2) isEmpty
]

{ #category : 'tests' }
GossipBoundedAnswerTest >> testRequestsTakeNoMoreThanHalfTheBudgetWhileDeltasAreOwed [

	| packer digests withoutDeltas |
	digests := (1 to: 30) collect: [ :each |
		           { '10.0.1.' , each printString , ':4001'. 1. 5. 5. 0 } ].
	self addMember: '10.0.0.3:4003' keys: 2.
	packer := self ackPackerOfBudget: 600.
	table packAnswerToSynDigests: digests complete: true with: packer.
	withoutDeltas := packer message copy.
	withoutDeltas at: 6 put: #(  ).
	self assert: (GossipPacker sizeOf: withoutDeltas) <= 300.
	self assert: (GossipPacker sizeOf: withoutDeltas) > 250.
	self assert: (packer partAt: 2) size equals: 1.
	self assert: packer size <= 600.
	self assert: packer size equals: (STON toString: packer message) size
]

{ #category : 'tests' }
GossipBoundedAnswerTest >> testTheMarkDecidesOnTheMaxVersionAndTheMarkOfTheOtherSide [
	"The member has fifteen entries and a mark at 10. The other side is started over only if its maxVersion and its mark are both below the mark."

	self addMember: '10.0.0.7:4007' keys: 15.
	(self memberAt: '10.0.0.7:4007' of: table) raiseLastGcVersionTo: 10.
	self
		assert: (self deltaFor: (self digestOf: '10.0.0.7:4007' version: 3 mark: 0)) fourth
		equals: 0.
	self
		assert: (self deltaFor: (self digestOf: '10.0.0.7:4007' version: 3 mark: 5)) fourth
		equals: 0.
	self
		assert: (self deltaFor: (self digestOf: '10.0.0.7:4007' version: 3 mark: 10)) fourth
		equals: 3.
	self
		assert: (self deltaFor: (self digestOf: '10.0.0.7:4007' version: 12 mark: 0)) fourth
		equals: 12.
	self
		assert: (self deltaFor: (self digestOf: '10.0.0.7:4007' version: 10 mark: 0)) fourth
		equals: 10.
	self
		assert: (self deltaFor: (self digestOf: '10.0.0.7:4007' version: 15 mark: 0))
		equals: nil
]
