"
Deletions between two tables, by hand, with a clock that is moved on by the test: what an entry of two places does to a copy, what the copy keeps and logs, how the beat clears tombstones away by the clock of whoever holds them, and what a table that is behind the mark is sent.
"
Class {
	#name : 'GossipTombstoneTableTest',
	#superclass : 'TestCase',
	#instVars : [
		'clock',
		'a',
		'b',
		'tableA',
		'tableB'
	],
	#category : 'Gossip-Tests',
	#package : 'Gossip-Tests'
}

{ #category : 'running' }
GossipTombstoneTableTest >> exchange: anAsker with: anAnswerer [
	"One syn, its ack and its ack2 between two tables. Answers what the ack and the ack2 carried."

	| answer ack2 |
	answer := anAnswerer answerSynDigests: anAsker digests.
	anAsker applyDeltas: answer second.
	ack2 := anAsker answerAckDigests: answer first.
	anAnswerer applyDeltas: ack2.
	^ { answer first. answer second. ack2 }
]

{ #category : 'running' }
GossipTombstoneTableTest >> newGossiperNumber: anIndex [

	^ TestGossiper new
		  address: { 10. 0. 0. anIndex } asByteArray;
		  port: 4000 + anIndex;
		  clock: clock;
		  tombstoneGracePeriod: 10 minutes;
		  yourself
]

{ #category : 'running' }
GossipTombstoneTableTest >> setUp [

	super setUp.
	clock := GossipManualClock from: (DateAndTime year: 2026 month: 12 day: 14).
	a := self newGossiperNumber: 1.
	b := self newGossiperNumber: 2.
	tableA := GossipMemberTable for: a.
	tableB := GossipMemberTable for: b.
	tableA ownState setKey: 'k1' value: 1.
	tableA ownState setKey: 'k2' value: 2
]

{ #category : 'private' }
GossipTombstoneTableTest >> stateOfAAt: aTable [

	^ aTable memberAt: tableA ownAddress ifAbsent: [ nil ]
]

{ #category : 'tests' }
GossipTombstoneTableTest >> testADeletionComesAsATombstoneAndTheCopyLosesTheKey [

	self exchange: tableB with: tableA.
	tableA ownState deleteKey: 'k1' at: clock now.
	self exchange: tableB with: tableA.
	self
		assert: ((self stateOfAAt: tableB) valueOfKey: 'k1' ifAbsent: [ #absent ])
		equals: #absent.
	self assert: ((self stateOfAAt: tableB) versionOfTombstone: 'k1') equals: 3.
	self assert: (self stateOfAAt: tableB) maxVersion equals: 3
]

{ #category : 'tests' }
GossipTombstoneTableTest >> testADeletionIsAnEntryOfTwoPlaces [

	| delta |
	tableA ownState deleteKey: 'k1' at: clock now.
	delta := tableA ownState deltaAfter: 0.
	self assert: (delta at: 7) equals: {
			{ 'k2'. 2. 2 }.
			{ 'k1'. 3 } }
]

{ #category : 'tests' }
GossipTombstoneTableTest >> testADeletionOfAKeyTheCopyHadIsLoggedOnce [

	self exchange: tableB with: tableA.
	tableA ownState deleteKey: 'k1' at: clock now.
	self exchange: tableB with: tableA.
	self exchange: tableB with: tableA.
	self
		assert: (b loggedLines count: [ :each | each includesSubstring: 'takes back k1' ])
		equals: 1
]

{ #category : 'tests' }
GossipTombstoneTableTest >> testADeletionOfAKeyTheCopyNeverHeardOfLogsNothing [

	tableA ownState deleteKey: 'k1' at: clock now.
	self exchange: tableB with: tableA.
	self deny: (b loggedLines anySatisfy: [ :each | each includesSubstring: 'takes back' ])
]

{ #category : 'tests' }
GossipTombstoneTableTest >> testATableBehindTheMarkIsStartedOverAndNothingOfWhatItHeldComesBack [

	self exchange: tableB with: tableA.
	tableA ownState deleteKey: 'k1' at: clock now.
	clock advanceBy: 11 minutes.
	tableA beat.
	self assert: tableA ownState lastGcVersion equals: 3.
	self exchange: tableB with: tableA.
	self
		assert: ((self stateOfAAt: tableB) valueOfKey: 'k1' ifAbsent: [ #absent ])
		equals: #absent.
	self assert: (self stateOfAAt: tableB) lastGcVersion equals: 3.
	self assert: (self stateOfAAt: tableB) numberOfTombstones equals: 0
]

{ #category : 'tests' }
GossipTombstoneTableTest >> testATombstoneBelowTheMarkOfTheCopyIsNotKept [

	self exchange: tableB with: tableA.
	(self stateOfAAt: tableB) raiseLastGcVersionTo: 3.
	tableB
		applyDelta: {
				tableA ownAddress.
				a generation.
				0.
				2.
				3.
				3.
				{ { 'k1'. 3 } } }.
	self assert: (self stateOfAAt: tableB) numberOfTombstones equals: 0.
	self
		assert: ((self stateOfAAt: tableB) valueOfKey: 'k1' ifAbsent: [ #absent ])
		equals: #absent
]

{ #category : 'tests' }
GossipTombstoneTableTest >> testDigestsThatDifferOnlyInTheMarkTriggerNothing [

	self exchange: tableB with: tableA.
	tableA ownState deleteKey: 'k1' at: clock now.
	self exchange: tableB with: tableA.
	clock advanceBy: 11 minutes.
	tableA beat.
	self
		assert: (self stateOfAAt: tableB) maxVersion
		equals: tableA ownState maxVersion.
	self deny: (self stateOfAAt: tableB) lastGcVersion = tableA ownState lastGcVersion.
	self assertEmpty: (self exchange: tableB with: tableA) first.
	self assertEmpty: (self exchange: tableB with: tableA) second.
	self assertEmpty: (self exchange: tableA with: tableB) second
]

{ #category : 'tests' }
GossipTombstoneTableTest >> testTheBeatClearsTheCopiesByTheClockOfWhoHoldsThem [

	self exchange: tableB with: tableA.
	tableA ownState deleteKey: 'k1' at: clock now.
	self exchange: tableB with: tableA.
	clock advanceBy: 9 minutes.
	tableB beat.
	self assert: (self stateOfAAt: tableB) numberOfTombstones equals: 1.
	clock advanceBy: 2 minutes.
	tableB beat.
	self assert: (self stateOfAAt: tableB) numberOfTombstones equals: 0.
	self assert: (self stateOfAAt: tableB) lastGcVersion equals: 3.
	self assert: (self stateOfAAt: tableB) maxVersion equals: 3.
	self assert: tableA ownState numberOfTombstones equals: 1
]
