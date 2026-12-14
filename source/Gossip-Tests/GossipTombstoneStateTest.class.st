"
What a member keeps of a key that was deleted: a tombstone beside the entries, with the version of the deletion and the moment its holder learned of it. The readers see a deleted key as one that is not there, what is sent is the entries and the tombstones in the order of their version, and what is cleared away raises the mark and nothing else.
"
Class {
	#name : 'GossipTombstoneStateTest',
	#superclass : 'TestCase',
	#instVars : [
		'state',
		'start'
	],
	#category : 'Gossip-Tests',
	#package : 'Gossip-Tests'
}

{ #category : 'running' }
GossipTombstoneStateTest >> setUp [

	super setUp.
	start := DateAndTime year: 2026 month: 12 day: 14.
	state := GossipMemberState address: '10.0.0.1:4001' generation: 1.
	state setKey: 'a' value: 1.
	state setKey: 'b' value: 2.
	state setKey: 'c' value: nil
]

{ #category : 'tests' }
GossipTombstoneStateTest >> testADeletionAtTheSourceCountsTheNextVersionAndLeavesATombstone [

	| version |
	version := state deleteKey: 'b' at: start.
	self assert: version equals: 4.
	self assert: state maxVersion equals: 4.
	self assert: (state valueOfKey: 'b' ifAbsent: [ #absent ]) equals: #absent.
	self assert: (state versionOfTombstone: 'b') equals: 4.
	self assert: state numberOfTombstones equals: 1
]

{ #category : 'tests' }
GossipTombstoneStateTest >> testADeletionOfAKeyThatIsNotThereOrAlreadyGoneCountsNoVersion [

	self assert: (state deleteKey: 'nothing' at: start) isNil.
	state deleteKey: 'a' at: start.
	self assert: (state deleteKey: 'a' at: start + 1 minute) isNil.
	self assert: state maxVersion equals: 4.
	self assert: (state versionOfTombstone: 'a') equals: 4.
	self assert: state numberOfTombstones equals: 1
]

{ #category : 'tests' }
GossipTombstoneStateTest >> testADeletionThatArrivesRemovesTheEntryAndSaysWhetherItWasHeld [

	self assert: (state removeKey: 'a' version: 4 at: start).
	self deny: (state removeKey: 'a' version: 4 at: start).
	self assert: (state valueOfKey: 'a' ifAbsent: [ #absent ]) equals: #absent.
	self assert: (state versionOfTombstone: 'a') equals: 4
]

{ #category : 'tests' }
GossipTombstoneStateTest >> testAKeyThatIsSetAgainTakesItsTombstoneAway [

	state deleteKey: 'a' at: start.
	state setKey: 'a' value: 9.
	self deny: (state hasTombstoneFor: 'a').
	self assert: (state valueOfKey: 'a' ifAbsent: [ nil ]) equals: 9.
	self assert: state maxVersion equals: 5
]

{ #category : 'tests' }
GossipTombstoneStateTest >> testAKeyThatIsSetByADeltaTakesItsTombstoneAway [

	state removeKey: 'x' version: 7 at: start.
	state setKey: 'x' value: 1 version: 9.
	self deny: (state hasTombstoneFor: 'x')
]

{ #category : 'tests' }
GossipTombstoneStateTest >> testAMarkAboveTheVersionOfADeletionKeepsNoTombstone [

	state raiseLastGcVersionTo: 5.
	state removeKey: 'p' version: 5 at: start.
	state removeKey: 'p' version: 4 at: start.
	self assert: state numberOfTombstones equals: 0.
	state removeKey: 'p' version: 6 at: start.
	self assert: state numberOfTombstones equals: 1
]

{ #category : 'tests' }
GossipTombstoneStateTest >> testClearingRaisesTheMarkToTheHighestVersionClearedAndLeavesTheMaxVersion [

	| cleared |
	state deleteKey: 'a' at: start.
	state deleteKey: 'b' at: start + 1 minute.
	state setKey: 'd' value: 1.
	cleared := state clearTombstonesOlderThan: start + 30 seconds.
	self assert: cleared equals: 1.
	self assert: state lastGcVersion equals: 4.
	self assert: state maxVersion equals: 6.
	self assert: (state hasTombstoneFor: 'b').
	cleared := state clearTombstonesOlderThan: start + 2 minutes.
	self assert: cleared equals: 1.
	self assert: state lastGcVersion equals: 5.
	self assert: state maxVersion equals: 6.
	self assert: state numberOfTombstones equals: 0
]

{ #category : 'tests' }
GossipTombstoneStateTest >> testClearingTakesEveryTombstoneBelowTheMarkWithIt [
	"Arrival order is version order, so age is version order too; if it ever were not, a tombstone below the mark would be one that is never cleared."

	state removeKey: 'x' version: 5 at: start + 5 minutes.
	state removeKey: 'y' version: 6 at: start.
	state clearTombstonesOlderThan: start + 1 minute.
	self assert: state lastGcVersion equals: 6.
	self assert: state numberOfTombstones equals: 0
]

{ #category : 'tests' }
GossipTombstoneStateTest >> testClearingWhereNothingIsOldEnoughChangesNothing [

	state deleteKey: 'a' at: start.
	self assert: (state clearTombstonesOlderThan: start) equals: 0.
	self assert: state lastGcVersion equals: 0.
	self assert: state numberOfTombstones equals: 1
]

{ #category : 'tests' }
GossipTombstoneStateTest >> testEntriesAndTombstonesAreSentInTheOrderOfTheirVersion [

	state deleteKey: 'a' at: start.
	state setKey: 'd' value: 'x'.
	state deleteKey: 'c' at: start.
	self
		assert: (state entriesAfter: 0)
		equals: {
				{ 'b'. 2. 2 }.
				{ 'a'. 4 }.
				{ 'd'. 5. 'x' }.
				{ 'c'. 6 } }.
	self assert: (state entriesAfter: 4) equals: {
			{ 'd'. 5. 'x' }.
			{ 'c'. 6 } }
]

{ #category : 'tests' }
GossipTombstoneStateTest >> testNilIsAValueAndNotADeletion [

	self assert: (state valueOfKey: 'c' ifAbsent: [ #absent ]) equals: nil.
	self assert: (state entriesAfter: 2) equals: { { 'c'. 3. nil } }
]

{ #category : 'tests' }
GossipTombstoneStateTest >> testStartingOverTakesTheTombstonesAway [

	state deleteKey: 'a' at: start.
	state discardEntries.
	self assert: state numberOfTombstones equals: 0.
	self assert: state maxVersion equals: 0
]

{ #category : 'tests' }
GossipTombstoneStateTest >> testTheNumberOfEntriesAfterAVersionCountsTombstonesToo [

	state deleteKey: 'a' at: start.
	self assert: (state numberOfEntriesAfter: 0) equals: 3.
	self assert: (state numberOfEntriesAfter: 3) equals: 1.
	self assert: (state numberOfEntriesAfter: 4) equals: 0
]

{ #category : 'tests' }
GossipTombstoneStateTest >> testTheReadersDoNotSeeADeletedKey [

	| seen |
	state deleteKey: 'a' at: start.
	seen := Set new.
	state keysAndValuesDo: [ :key :value | seen add: key ].
	self assert: seen equals: #( 'b' 'c' ) asSet
]
