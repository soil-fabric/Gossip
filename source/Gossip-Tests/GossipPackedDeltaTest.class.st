"
How much of a member's delta a datagram takes (GossipPacker>>addDeltaOf:after:to:): all of it if it fits, otherwise up to the last entry that does, with that entry's version as the maxVersion of the delta, and nothing of a member whose first entry does not fit. The size is counted with the maxVersion the delta would have if it ended where it ends, because its digits are part of the text.
"
Class {
	#name : 'GossipPackedDeltaTest',
	#superclass : 'TestCase',
	#instVars : [
		'state'
	],
	#category : 'Gossip-Tests',
	#package : 'Gossip-Tests'
}

{ #category : 'private' }
GossipPackedDeltaTest >> head [

	^ { 2. 'alpha'. 'ack2'. '10.0.0.9:4009' }
]

{ #category : 'private' }
GossipPackedDeltaTest >> packerOfBudget: anInteger [

	^ GossipPacker budget: anInteger head: self head parts: 1 tail: #(  )
]

{ #category : 'running' }
GossipPackedDeltaTest >> setUp [
	"Twelve entries, which takes the versions over the step from one digit to two, with a heartbeat that has moved."

	super setUp.
	state := GossipMemberState address: '10.0.0.1:4001' generation: 1765700000000.
	1 to: 12 do: [ :each |
		state
			setKey: 'key.' , each printString
			value: 'value of ' , each printString ].
	3 timesRepeat: [ state beat ]
]

{ #category : 'private' }
GossipPackedDeltaTest >> sizeOfDelta: aDelta [
	"The text of the whole datagram with only that delta in it."

	^ (STON toString: self head , { { aDelta } }) size
]

{ #category : 'tests' }
GossipPackedDeltaTest >> testADeltaFromAVersionCarriesWhatIsAboveIt [

	| packer delta |
	packer := self packerOfBudget: 5000.
	self assert: (packer addDeltaOf: state after: 9 to: 1).
	delta := (packer partAt: 1) first.
	self assert: (delta at: 4) equals: 9.
	self assert: (delta at: 5) equals: 12.
	self assert: (delta at: 7) size equals: 3.
	self assert: (delta at: 7) first second equals: 10
]

{ #category : 'tests' }
GossipPackedDeltaTest >> testADeltaThatFitsIsTheWholeDelta [

	| packer |
	packer := self packerOfBudget: 5000.
	self assert: (packer addDeltaOf: state after: 0 to: 1).
	self assert: (packer partAt: 1) equals: { state deltaAfter: 0 }.
	self assert: packer size equals: (STON toString: packer message) size
]

{ #category : 'tests' }
GossipPackedDeltaTest >> testADeltaThatIsCutEndsAtTheLastEntryThatFitsForEveryBudget [
	"For every budget from nothing to the whole: what is packed is a prefix of the entries, its maxVersion is that of the last entry (that of the member if it is the whole), its size is the size of its text, and one entry more would not have fitted."

	| whole wholeSize lastCount cut |
	whole := state deltaAfter: 0.
	wholeSize := self sizeOfDelta: whole.
	lastCount := 0.
	cut := false.
	1 to: wholeSize + 5 do: [ :budget |
		| packer delta count entries next |
		packer := self packerOfBudget: budget.
		(packer addDeltaOf: state after: 0 to: 1) ifTrue: [
			delta := (packer partAt: 1) first.
			entries := delta at: 7.
			count := entries size.
			self assert: count >= lastCount.
			lastCount := count.
			self assert: entries equals: ((whole at: 7) first: count).
			self
				assert: (delta at: 5)
				equals: (count = (whole at: 7) size
						 ifTrue: [ state maxVersion ]
						 ifFalse: [ entries last second ]).
			self assert: packer size equals: (STON toString: packer message) size.
			self assert: packer size <= budget.
			count < (whole at: 7) size ifTrue: [
				cut := true.
				next := (whole at: 7) first: count + 1.
				self
					assert: (self sizeOfDelta: {
								 (whole at: 1).
								 (whole at: 2).
								 (whole at: 3).
								 0.
								 (count + 1 = (whole at: 7) size
									  ifTrue: [ state maxVersion ]
									  ifFalse: [ next last second ]).
								 0.
								 next })
					> budget ] ] ].
	self assert: cut.
	self assert: lastCount equals: 12
]

{ #category : 'tests' }
GossipPackedDeltaTest >> testAMemberWhoseFirstEntryDoesNotFitIsLeftOutAndTheNextOneIsPacked [

	| packer big small |
	big := GossipMemberState address: '10.0.0.2:4002' generation: 5.
	big setKey: 'first' value: (String new: 500 withAll: $x).
	big setKey: 'second' value: 'y'.
	small := GossipMemberState address: '10.0.0.3:4003' generation: 6.
	small setKey: 'only' value: 'z'.
	packer := self packerOfBudget: 400.
	self deny: (packer addDeltaOf: big after: 0 to: 1).
	self assert: (packer partAt: 1) isEmpty.
	self assert: (packer addDeltaOf: small after: 0 to: 1).
	self assert: (packer partAt: 1) equals: { small deltaAfter: 0 }.
	self assert: packer size equals: (STON toString: packer message) size
]

{ #category : 'tests' }
GossipPackedDeltaTest >> testAMemberWithNothingToGiveIsAddedIfItsHeadFits [

	| empty packer |
	empty := GossipMemberState address: '10.0.0.2:4002' generation: 5.
	packer := self packerOfBudget: 5000.
	self assert: (packer addDeltaOf: empty after: 0 to: 1).
	self assert: (packer partAt: 1) equals: { empty deltaAfter: 0 }.
	self deny: ((self packerOfBudget: 60) addDeltaOf: empty after: 0 to: 1)
]

{ #category : 'tests' }
GossipPackedDeltaTest >> testTheSecondDeltaOfADatagramIsCountedWithItsComma [

	| packer other |
	other := GossipMemberState address: '10.0.0.2:4002' generation: 6.
	other setKey: 'busy' value: 3.
	packer := self packerOfBudget: 5000.
	packer addDeltaOf: state after: 0 to: 1.
	packer addDeltaOf: other after: 0 to: 1.
	self assert: (packer partAt: 1) size equals: 2.
	self assert: packer size equals: (STON toString: packer message) size
]
