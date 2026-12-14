"
Deletions in a small cluster of the scuttlebutt protocol on the loopback network, with a clock for each gossiper that the test moves on and a grace period of ten minutes that passes in an instant. Nothing here waits: a round is every gossiper speaking once.

The budget is 400, so that a member with a score of keys is more than a datagram carries and a delta that starts from the beginning is cut; every gossiper has a Random with a seed. Nothing writes a deletion through the public interface yet, so the tests make it at the source of the member, in its state.
"
Class {
	#name : 'GossipTombstoneClusterTest',
	#superclass : 'TestCase',
	#instVars : [
		'network',
		'start'
	],
	#category : 'Gossip-Tests',
	#package : 'Gossip-Tests'
}

{ #category : 'private' }
GossipTombstoneClusterTest >> addNewMember [

	| new |
	new := network
		       addGossiperNumber: network gossipers size + 1
		       protocol: #scuttlebutt.
	self prepare: new index: 99.
	new seedNodes: ((network gossipers first: 2) collect: #localEndpoint).
	^ new
]

{ #category : 'private' }
GossipTombstoneClusterTest >> advanceAll: aDuration [

	network gossipers do: [ :each | each clock advanceBy: aDuration ]
]

{ #category : 'private' }
GossipTombstoneClusterTest >> assertAtRestForRounds: aCount [
	"Nothing in any ack or ack2: no request and no delta."

	network forgetDatagrams.
	network roundsTimes: aCount.
	(network datagramsOfKind: #ack) do: [ :each |
		self assertEmpty: (STON fromString: each third) fifth.
		self assertEmpty: (STON fromString: each third) sixth ].
	(network datagramsOfKind: #ack2) do: [ :each |
		self assertEmpty: (STON fromString: each third) fifth ].
	self assert: (network datagramsOfKind: #ack) size > 0
]

{ #category : 'private' }
GossipTombstoneClusterTest >> assertNoDatagramIsOverTheBudget [

	network datagrams do: [ :each | self assert: each second <= 400 ]
]

{ #category : 'private' }
GossipTombstoneClusterTest >> converge [

	self assert: (self roundsUntil: [ self everyoneKnowsEverything ] limit: 40) <= 40
]

{ #category : 'private' }
GossipTombstoneClusterTest >> delete: aKey at: aGossiper [
	"At the source, in the state of the member; answers the version."

	^ aGossiper protocol table ownState
		  deleteKey: aKey
		  at: aGossiper clock now
]

{ #category : 'private' }
GossipTombstoneClusterTest >> everyoneKnowsEverything [

	^ network gossipers allSatisfy: [ :reader |
		  network gossipers allSatisfy: [ :writer |
			  writer == reader or: [
				  (reader valuesWithKeyPrefix: '' atMember: writer localEndpoint)
				  = (writer valuesWithKeyPrefix: '' atMember: writer localEndpoint) ] ] ]
]

{ #category : 'private' }
GossipTombstoneClusterTest >> holds: aKey at: aReader of: aWriter [

	^ (aReader
		   valueOfKey: aKey
		   atMember: aWriter localEndpoint
		   ifAbsent: [ #absent ]) ~= #absent
]

{ #category : 'private' }
GossipTombstoneClusterTest >> nobodyHolds: aKey of: aWriter exceptAt: aGossiper [

	^ (network gossipers reject: [ :each | each == aGossiper ]) noneSatisfy: [ :each |
		  each ~~ aWriter and: [ self holds: aKey at: each of: aWriter ] ]
]

{ #category : 'private' }
GossipTombstoneClusterTest >> prepare: aGossiper index: anIndex [

	aGossiper budget: 400.
	aGossiper random: (Random seed: anIndex).
	aGossiper clock: (GossipManualClock from: start).
	aGossiper tombstoneGracePeriod: 10 minutes.
	1 to: 3 do: [ :each |
		aGossiper
			stateAt: 'database.' , aGossiper localEndpoint port printString , '.' , each printString
			put: 'primary' ]
]

{ #category : 'private' }
GossipTombstoneClusterTest >> roundsUntil: aBlock limit: aLimit [

	| rounds |
	rounds := 0.
	[ rounds <= aLimit and: [ aBlock value not ] ] whileTrue: [
		network roundsTimes: 1.
		rounds := rounds + 1 ].
	^ rounds
]

{ #category : 'running' }
GossipTombstoneClusterTest >> setUp [

	super setUp.
	start := DateAndTime year: 2026 month: 12 day: 14.
	network := GossipLoopbackNetwork clusterOf: 5 protocol: #scuttlebutt.
	network gossipers withIndexDo: [ :each :index |
		self prepare: each index: index ].
	self converge
]

{ #category : 'tests' }
GossipTombstoneClusterTest >> testADeletedKeyVanishesForAllAndAfterTheGraceNoTombstoneIsLeftAndEveryMarkStandsAtItsVersion [

	| writer version key |
	writer := network gossipers first.
	key := 'database.' , writer localEndpoint port printString , '.1'.
	version := self delete: key at: writer.
	self assert: (self roundsUntil: [ self nobodyHolds: key of: writer exceptAt: writer ] limit: 20) <= 20.
	self assert: self tombstonesAnywhere equals: 5.
	self advanceAll: 11 minutes.
	network roundsTimes: 1.
	self assert: self tombstonesAnywhere equals: 0.
	network gossipers do: [ :each |
		| copy |
		copy := each protocol table
			        memberAt: writer protocol table ownAddress
			        ifAbsent: [ nil ].
		self assert: copy lastGcVersion equals: version.
		self assert: copy maxVersion equals: version ]
]

{ #category : 'tests' }
GossipTombstoneClusterTest >> testAKeyThatIsDeletedAndSetAgainBeforeAnyRoundIsTheNewValueEverywhere [

	| writer key |
	writer := network gossipers first.
	key := 'database.' , writer localEndpoint port printString , '.1'.
	self delete: key at: writer.
	writer protocol table ownState setKey: key value: 'at once'.
	self converge.
	network gossipers do: [ :each |
		self
			assert: (each
					 valueOfKey: key
					 atMember: writer localEndpoint
					 ifAbsent: [ #absent ])
			equals: 'at once' ].
	self assert: self tombstonesAnywhere equals: 0
]

{ #category : 'tests' }
GossipTombstoneClusterTest >> testAKeyThatIsDeletedAndSetAgainIsTheNewValueEverywhere [

	| writer key |
	writer := network gossipers first.
	key := 'database.' , writer localEndpoint port printString , '.1'.
	self delete: key at: writer.
	self converge.
	writer protocol table ownState setKey: key value: 'again'.
	self converge.
	network gossipers do: [ :each |
		self
			assert: (each
					 valueOfKey: key
					 atMember: writer localEndpoint
					 ifAbsent: [ #absent ])
			equals: 'again' ].
	self advanceAll: 11 minutes.
	network roundsTimes: 1.
	self assert: self tombstonesAnywhere equals: 0
]

{ #category : 'tests' }
GossipTombstoneClusterTest >> testAMemberCutOffLongerThanTheGraceThatStillHoldsTheKeyIsStartedOverAndTheKeyComesBackAtNoOtherMember [

	| writer cut key |
	writer := network gossipers first.
	cut := network gossipers last.
	key := 'database.' , writer localEndpoint port printString , '.2'.
	self assert: (self holds: key at: cut of: writer).
	network cutOff: cut.
	self delete: key at: writer.
	self roundsUntil: [ self nobodyHolds: key of: writer exceptAt: cut ] limit: 20.
	self advanceAll: 11 minutes.
	network roundsTimes: 2.
	self assert: (self holds: key at: cut of: writer).
	network heal.
	self
		assert: (self roundsUntil: [
				 self assert: (self nobodyHolds: key of: writer exceptAt: cut).
				 (self holds: key at: cut of: writer) not and: [
					 self everyoneKnowsEverything ] ] limit: 30)
		<= 30.
	self assert: self tombstonesAnywhere equals: 0.
	self assertNoDatagramIsOverTheBudget
]

{ #category : 'tests' }
GossipTombstoneClusterTest >> testANewMemberThatJoinsAfterTheClearingNeverSeesTheKey [

	| writer key new rounds |
	writer := network gossipers first.
	key := 'database.' , writer localEndpoint port printString , '.3'.
	self delete: key at: writer.
	self converge.
	self advanceAll: 11 minutes.
	network roundsTimes: 1.
	new := self addNewMember.
	rounds := self
		          roundsUntil: [
			          self assert: (self holds: key at: new of: writer) not.
			          (new
				           valuesWithKeyPrefix: ''
				           atMember: writer localEndpoint) = (writer
				           valuesWithKeyPrefix: ''
				           atMember: writer localEndpoint) ]
		          limit: 30.
	self assert: rounds <= 30.
	self converge.
	self assert: self tombstonesAnywhere equals: 0
]

{ #category : 'tests' }
GossipTombstoneClusterTest >> testARestartOfTheWriterDuringTheGraceLeavesNothingBehind [

	| writer key |
	writer := network gossipers first.
	key := 'database.' , writer localEndpoint port printString , '.1'.
	self delete: key at: writer.
	self converge.
	self assert: self tombstonesAnywhere equals: 5.
	writer restart.
	writer
		stateAt: 'database.' , writer localEndpoint port printString , '.2'
		put: 'primary'.
	self converge.
	self assert: self tombstonesAnywhere equals: 0.
	network gossipers do: [ :each |
		self assert: (self holds: key at: each of: writer) not.
		self
			assert:
			(self
				 holds: 'database.' , writer localEndpoint port printString , '.2'
				 at: each
				 of: writer) ]
]

{ #category : 'tests' }
GossipTombstoneClusterTest >> testTheClusterIsAtRestAfterADeletionAlsoWhileAndAfterTheMembersClearAwayAtDifferentTimes [

	| writer |
	writer := network gossipers first.
	self delete: 'database.' , writer localEndpoint port printString , '.1' at: writer.
	self converge.
	self assertAtRestForRounds: 3.
	"two clear away before the others: the marks differ at the same maxVersion"
	(network gossipers first: 2) do: [ :each | each clock advanceBy: 11 minutes ].
	(network gossipers first: 2) do: [ :each |
		each gossip.
		network deliverAll ].
	self assertAtRestForRounds: 3.
	self advanceAll: 11 minutes.
	self assertAtRestForRounds: 3.
	self assert: self tombstonesAnywhere equals: 0.
	self assertAtRestForRounds: 3
]

{ #category : 'tests' }
GossipTombstoneClusterTest >> testTheSameThroughADeltaFromTheStartThatIsCutWithNoStandstill [

	| writer cut key keys startedOver |
	writer := network gossipers first.
	cut := network gossipers last.
	1 to: 20 do: [ :each |
		writer stateAt: 'bulk.' , each printString put: 'value ' , each printString ].
	self converge.
	key := 'bulk.5'.
	self assert: (self holds: key at: cut of: writer).
	network cutOff: cut.
	self delete: key at: writer.
	self roundsUntil: [ self nobodyHolds: key of: writer exceptAt: cut ] limit: 20.
	self advanceAll: 11 minutes.
	network roundsTimes: 2.
	network heal.
	network forgetDatagrams.
	self
		assert: (self roundsUntil: [
				 self assert: (self nobodyHolds: key of: writer exceptAt: cut).
				 self everyoneKnowsEverything ] limit: 40)
		<= 40.
	self assert: (self holds: key at: cut of: writer) not.
	startedOver := (network datagramsOfKind: #ack) , (network datagramsOfKind: #ack2)
		               anySatisfy: [ :each |
			               | message |
			               message := STON fromString: each third.
			               (message last isArray and: [ message last notEmpty ])
				               and: [
					               message last anySatisfy: [ :delta |
						               delta isArray and: [
							               delta size = 7 and: [
								               (delta at: 1) = writer protocol table ownAddress
									               and: [
										               (delta at: 4) = 0 and: [
											               (delta at: 6) > 0
												               and: [ (delta at: 5) < writer protocol table ownState maxVersion ] ] ] ] ] ] ] ].
	self assert: startedOver.
	self assertNoDatagramIsOverTheBudget
]

{ #category : 'private' }
GossipTombstoneClusterTest >> tombstonesAnywhere [
	"How many tombstones all the gossipers hold of all the members."

	^ network gossipers inject: 0 into: [ :sum :gossiper |
		  sum + (gossiper protocol table addresses inject: 0 into: [ :inner :address |
			   inner
			   + (gossiper protocol table
					    memberAt: address
					    ifAbsent: [ nil ]) numberOfTombstones ]) ]
]
