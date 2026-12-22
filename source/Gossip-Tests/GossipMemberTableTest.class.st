"
The table of the scuttlebutt protocol with nothing else around it: the tables of three gossipers, no sockets and no datagrams, and the digests and the deltas handed over by hand as the protocol would hand them.
"
Class {
	#name : 'GossipMemberTableTest',
	#superclass : 'TestCase',
	#instVars : [
		'clock',
		'a',
		'b',
		'c',
		'tableA',
		'tableB',
		'tableC'
	],
	#category : 'Gossip-Tests',
	#package : 'Gossip-Tests'
}

{ #category : 'running' }
GossipMemberTableTest >> exchange: anAsker with: anAnswerer [
	"One syn, its ack and its ack2 between two tables. Answers what the ack and the ack2 carried, as an array of the digests and the deltas of the ack and the deltas of the ack2."

	| answer ack2 |
	answer := anAnswerer answerSynDigests: anAsker digests.
	anAsker applyDeltas: answer second.
	ack2 := anAsker answerAckDigests: answer first.
	anAnswerer applyDeltas: ack2.
	^ { answer first. answer second. ack2 }
]

{ #category : 'running' }
GossipMemberTableTest >> newGossiperNumber: anIndex [

	^ TestGossiper new
		  address: { 10. 0. 0. anIndex } asByteArray;
		  port: 4000 + anIndex;
		  clock: clock;
		  yourself
]

{ #category : 'running' }
GossipMemberTableTest >> setUp [

	super setUp.
	clock := GossipManualClock from: (DateAndTime year: 2026 month: 12 day: 13).
	a := self newGossiperNumber: 1.
	b := self newGossiperNumber: 2.
	c := self newGossiperNumber: 3.
	tableA := GossipMemberTable for: a.
	tableB := GossipMemberTable for: b.
	tableC := GossipMemberTable for: c.
	tableA ownState setKey: 'service.base' value: '10.0.0.1:80'.
	tableB ownState setKey: 'service.meta' value: '10.0.0.2:80'.
	tableC ownState setKey: 'busy' value: 3
]

{ #category : 'tests' }
GossipMemberTableTest >> testACopyThatIsLevelIsNotAskedForAnything [
	| carried |
	self exchange: tableA with: tableB.
	carried := self exchange: tableA with: tableB.
	self assertEmpty: carried first.
	self assertEmpty: carried second.
	self assertEmpty: carried third
]

{ #category : 'tests' }
GossipMemberTableTest >> testADeltaFromAnOlderIncarnationIsDropped [
	| old |
	self exchange: tableA with: tableB.
	old := (tableB memberAt: tableA ownAddress ifAbsent: [ nil ]) deltaAfter: 0.
	tableA := GossipMemberTable for: a.
	a restart.
	tableA ownState setKey: 'service.other' value: 'after'.
	self exchange: tableA with: tableB.
	tableB applyDeltas: { old }.
	self
		assert: ((tableB memberAt: tableA ownAddress ifAbsent: [ nil ])
				 valueOfKey: 'service.base'
				 ifAbsent: [ #gone ])
		equals: #gone
]

{ #category : 'tests' }
GossipMemberTableTest >> testADeltaFromAnOlderIncarnationWithMoreVersionsIsDropped [
	"The generation decides, not the versions: the old incarnation had written
	more than the new one has by now, so its versions are above the copy's and
	would be taken if the delta were read as one about the same incarnation."

	| old |
	tableA ownState setKey: 'first' value: 1.
	tableA ownState setKey: 'second' value: 2.
	tableA ownState setKey: 'third' value: 3.
	self exchange: tableA with: tableB.
	old := (tableB memberAt: tableA ownAddress ifAbsent: [ nil ]) deltaAfter: 0.
	tableA := GossipMemberTable for: a.
	a restart.
	tableA ownState setKey: 'after' value: 'restart'.
	self exchange: tableA with: tableB.
	tableB applyDeltas: { old }.
	self
		assert: ((tableB memberAt: tableA ownAddress ifAbsent: [ nil ])
				 valueOfKey: 'third'
				 ifAbsent: [ #gone ])
		equals: #gone.
	self
		assert: ((tableB memberAt: tableA ownAddress ifAbsent: [ nil ])
				 valueOfKey: 'after'
				 ifAbsent: [ #gone ])
		equals: 'restart'
]

{ #category : 'tests' }
GossipMemberTableTest >> testADeltaThatLeavesAGapIsDropped [
	| delta |
	tableA ownState setKey: 'second' value: 2.
	tableA ownState setKey: 'third' value: 3.
	delta := tableA ownState deltaAfter: 1.
	tableB applyDeltas: { delta }.
	self assert: (tableB memberAt: tableA ownAddress ifAbsent: [ nil ]) maxVersion equals: 0.
	self
		assert: ((tableB memberAt: tableA ownAddress ifAbsent: [ nil ])
				 valueOfKey: 'second'
				 ifAbsent: [ #none ])
		equals: #none
]

{ #category : 'tests' }
GossipMemberTableTest >> testAHeartbeatAloneIsNoDelta [
	"The heartbeats move every round and the keys do not: what is exchanged is digests."
	| carried |
	self exchange: tableA with: tableB.
	tableA beat.
	tableA beat.
	carried := self exchange: tableA with: tableB.
	self assertEmpty: carried first.
	self assertEmpty: carried second.
	self assertEmpty: carried third.
	self
		assert: (tableB memberAt: tableA ownAddress ifAbsent: [ nil ]) heartbeat
		equals: 2
]

{ #category : 'tests' }
GossipMemberTableTest >> testAHeartbeatThatMovedStampsTheMemberAsSeenWhoeverTellsIt [
	"Relay counts: the digest comes from a third table, and it is the heartbeat of the member that moved."
	| seen |
	self exchange: tableA with: tableB.
	self exchange: tableB with: tableC.
	self exchange: tableC with: tableB.
	seen := tableC lastSeenOf: tableA ownAddress.
	self assert: seen notNil.
	clock advanceBy: 30 seconds.
	tableA beat.
	self exchange: tableA with: tableB.
	self exchange: tableB with: tableC.
	self assert: (tableC lastSeenOf: tableA ownAddress) equals: seen + 30 seconds
]

{ #category : 'tests' }
GossipMemberTableTest >> testAMemberHeardOfAgainUnchangedIsNotStampedAgain [
	| seen |
	tableA beat.
	self exchange: tableA with: tableB.
	self exchange: tableB with: tableC.
	seen := tableC lastSeenOf: tableA ownAddress.
	clock advanceBy: 30 seconds.
	self exchange: tableB with: tableC.
	self exchange: tableC with: tableB.
	self assert: (tableC lastSeenOf: tableA ownAddress) equals: seen
]

{ #category : 'tests' }
GossipMemberTableTest >> testAMemberNeverHeardOfHasNoMomentOfBeingSeen [
	self assert: (tableB lastSeenOf: tableA ownAddress) isNil
]

{ #category : 'tests' }
GossipMemberTableTest >> testAMemberNobodyMentionedGetsADeltaFromTheStart [
	| answer |
	self exchange: tableB with: tableC.
	answer := tableC answerSynDigests: tableA digests.
	self assertEmpty: (answer second select: [ :each | each first = tableA ownAddress ]).
	self assert: (answer second collect: #first) asSet equals: { tableB ownAddress. tableC ownAddress } asSet.
	self assert: (answer first collect: #first) asSet equals: { tableA ownAddress } asSet
]

{ #category : 'tests' }
GossipMemberTableTest >> testAMemberThatRestartedReplacesWhatWasHeld [
	self exchange: tableA with: tableB.
	a restart.
	tableA := GossipMemberTable for: a.
	tableA ownState setKey: 'service.other' value: 'after'.
	self exchange: tableA with: tableB.
	self
		assert: (tableB memberAt: tableA ownAddress ifAbsent: [ nil ]) generation
		equals: a generation.
	self
		assert: ((tableB memberAt: tableA ownAddress ifAbsent: [ nil ])
				 valueOfKey: 'service.base'
				 ifAbsent: [ #gone ])
		equals: #gone.
	self
		assert: ((tableB memberAt: tableA ownAddress ifAbsent: [ nil ])
				 valueOfKey: 'service.other'
				 ifAbsent: [ #none ])
		equals: 'after'.
	self assert: (b loggedLines anySatisfy: [ :each | each includesSubstring: 'restarted' ])
]

{ #category : 'tests' }
GossipMemberTableTest >> testANewKeyIsAskedForByItsVersionAndComesAsADelta [
	| carried |
	self exchange: tableA with: tableB.
	tableA ownState setKey: 'busy' value: 5.
	carried := self exchange: tableA with: tableB.
	self assert: carried first size equals: 1.
	self assertEmpty: carried second.
	self assert: carried third size equals: 1.
	self assert: carried third first last equals: { { 'busy'. 2. 5 } }.
	self
		assert: ((tableB memberAt: tableA ownAddress ifAbsent: [ nil ])
				 valueOfKey: 'busy'
				 ifAbsent: [ nil ])
		equals: 5
]

{ #category : 'tests' }
GossipMemberTableTest >> testARecordedMemberIsKnownAndCanBeSeen [
	tableA recordMember: '10.0.0.9:4009' values: { ('busy' -> 2) } asDictionary seenAt: clock now.
	self assert: (tableA lastSeenOf: '10.0.0.9:4009') equals: clock now.
	self assert: (tableA memberAt: '10.0.0.9:4009' ifAbsent: [ nil ]) generation equals: 0
]

{ #category : 'tests' }
GossipMemberTableTest >> testAnEqualValueIsWrittenAgainWithTheNextVersion [
	tableA ownState setKey: 'service.base' value: '10.0.0.1:80'.
	self assert: (tableA ownState versionOfKey: 'service.base') equals: 2
]

{ #category : 'tests' }
GossipMemberTableTest >> testAnOlderDeltaDoesNotTakeTheCountersBack [
	| older newer |
	older := tableA ownState deltaAfter: 0.
	tableA ownState setKey: 'busy' value: 5.
	newer := tableA ownState deltaAfter: 0.
	tableB applyDeltas: { newer. older }.
	self assert: (tableB memberAt: tableA ownAddress ifAbsent: [ nil ]) maxVersion equals: 2.
	self
		assert: ((tableB memberAt: tableA ownAddress ifAbsent: [ nil ])
				 valueOfKey: 'busy'
				 ifAbsent: [ nil ])
		equals: 5
]

{ #category : 'tests' }
GossipMemberTableTest >> testAnOwnDigestAndAnOwnDeltaAreLeftAlone [
	| carried |
	tableA applyDeltas: { { tableA ownAddress. a generation + 5. 99. 0. 99. 0. { { 'forged'. 1. 1 } } } }.
	self assert: tableA ownState generation equals: a generation.
	self assert: (tableA ownState versionOfKey: 'forged') isNil.
	carried := tableA answerSynDigests: { { tableA ownAddress. a generation + 5. 99. 99. 0 } }.
	self assertEmpty: carried first.
	self assertEmpty: carried second
]

{ #category : 'tests' }
GossipMemberTableTest >> testTheLogSaysWhatMovedAndNotWhatWasOnlySaidAgain [
	| lines |
	self exchange: tableA with: tableB.
	lines := b loggedLines size.
	tableA ownState setKey: 'service.base' value: '10.0.0.1:80'.
	self exchange: tableA with: tableB.
	self assert: b loggedLines size equals: lines.
	tableA ownState setKey: 'service.base' value: '10.0.0.1:81'.
	self exchange: tableA with: tableB.
	self assert: (b loggedLines last includesSubstring: 'changes service.base')
]

{ #category : 'tests' }
GossipMemberTableTest >> testTwoTablesReachTheStateOfEachOther [
	self exchange: tableA with: tableB.
	self
		assert: ((tableB memberAt: tableA ownAddress ifAbsent: [ nil ])
				 valueOfKey: 'service.base'
				 ifAbsent: [ nil ])
		equals: '10.0.0.1:80'.
	self
		assert: ((tableA memberAt: tableB ownAddress ifAbsent: [ nil ])
				 valueOfKey: 'service.meta'
				 ifAbsent: [ nil ])
		equals: '10.0.0.2:80'.
	self assert: tableB addresses size equals: 2.
	self assert: tableA addresses size equals: 2
]
