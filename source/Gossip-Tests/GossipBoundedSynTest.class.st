"
The syn within the budget: this image's digest first and as many of the others as fit, drawn each time, and in the last place how many members are held; and what the receiver makes of it, which is that a member that the syn does not name is unknown to the sender only if the syn names everything the sender holds.
"
Class {
	#name : 'GossipBoundedSynTest',
	#superclass : 'TestCase',
	#instVars : [
		'gossiper',
		'network'
	],
	#category : 'Gossip-Tests',
	#package : 'Gossip-Tests'
}

{ #category : 'private' }
GossipBoundedSynTest >> addMembers: aCount to: aGossiper [
	"Members 10.0.1.1 to 10.0.1.n, each with two entries, as the datagrams of the others would have left them."

	1 to: aCount do: [ :each |
		aGossiper
			recordMember: (GossipEndpoint address: { 10. 0. 1. each } asByteArray port: 4001)
			values: (Dictionary new
					 at: 'service.base' put: '10.0.1.' , each printString , ':80';
					 at: 'busy' put: 0;
					 yourself)
			seenAt: nil ]
]

{ #category : 'private' }
GossipBoundedSynTest >> namedIn: aSyn [

	^ (aSyn at: 5) collect: #first
]

{ #category : 'running' }
GossipBoundedSynTest >> setUp [

	super setUp.
	gossiper := TestGossiper new
		            address: #[ 10 0 0 1 ];
		            port: 4001;
		            protocolName: #scuttlebutt;
		            cluster: 'alpha';
		            random: (Random seed: 1);
		            yourself.
	gossiper stateAt: 'service.base' put: '10.0.0.1:80'
]

{ #category : 'private' }
GossipBoundedSynTest >> synOf: aGossiper [

	^ aGossiper protocol synMessageFrom: aGossiper localEndpoint
]

{ #category : 'tests' }
GossipBoundedSynTest >> testASynMessageHasTheNumberOfMembersHeldInItsLastPlace [

	| syn |
	self addMembers: 4 to: gossiper.
	syn := self synOf: gossiper.
	self assert: syn size equals: 6.
	self assert: syn sixth equals: 5.
	self assert: (syn at: 5) size equals: 5
]

{ #category : 'tests' }
GossipBoundedSynTest >> testASynNamesTheOwnDigestFirst [

	self addMembers: 30 to: gossiper.
	1 to: 20 do: [ :each |
		self
			assert: (self namedIn: (self synOf: gossiper)) first
			equals: '10.0.0.1:4001' ]
]

{ #category : 'tests' }
GossipBoundedSynTest >> testASynOfAnObserverNamesNoSenderAndHoldsWhatItKnows [

	| observer syn |
	observer := TestGossiper new
		            address: #[ 10 0 0 8 ];
		            port: 4008;
		            protocolName: #scuttlebutt;
		            cluster: 'alpha';
		            yourself.
	self addMembers: 3 to: observer.
	syn := observer protocol synMessageFrom: nil.
	self assert: (syn at: 4) equals: nil.
	self assert: (syn at: 5) size equals: 3.
	self assert: syn sixth equals: 3
]

{ #category : 'tests' }
GossipBoundedSynTest >> testASynOfFewMembersIsCompleteAndNamesThemAll [

	| syn |
	self addMembers: 15 to: gossiper.
	syn := self synOf: gossiper.
	self assert: (syn at: 5) size equals: syn sixth.
	self assert: syn sixth equals: 16
]

{ #category : 'tests' }
GossipBoundedSynTest >> testASynOfManyMembersIsWithinTheBudgetAndNamesOnlySomeOfThem [

	| syn |
	self addMembers: 60 to: gossiper.
	syn := self synOf: gossiper.
	self assert: syn sixth equals: 61.
	self assert: (STON toString: syn) size <= 1200.
	self assert: (STON toString: syn) size > 1100.
	self assert: (syn at: 5) size < 61.
	self assert: (syn at: 5) size > 15.
	self assert: (self namedIn: syn) asSet size equals: (syn at: 5) size.
	self
		assert: (GossipPacker sizeOf: syn)
		equals: (STON toString: syn) size
]

{ #category : 'tests' }
GossipBoundedSynTest >> testAnIncompleteSynIsAnsweredFromWhatItNamesAndAsksForTheUnknown [
	"What it names is compared as ever: a member behind gets a delta, a member that is not known here is asked for."

	| table answer |
	self addMembers: 2 to: gossiper.
	table := gossiper protocol table.
	answer := table
		          answerSynDigests: {
				          { '10.0.1.1:4001'. 0. 0. 0. 0 }.
				          { '10.0.9.9:4001'. 5. 3. 3. 0 } }
		          complete: false.
	self assert: answer first size equals: 1.
	self assert: answer first first first equals: '10.0.9.9:4001'.
	self assert: answer second size equals: 1.
	self assert: answer second first first equals: '10.0.1.1:4001'
]

{ #category : 'tests' }
GossipBoundedSynTest >> testAnIncompleteSynLeavesTheMembersItDoesNotNameAlone [
	"The receiver holds five members that the sender has named none of. Told by a syn that holds more than it names they may be known to the sender and not drawn, so nothing is sent for them; told by a complete one they are unknown, and all are sent."

	| table |
	table := GossipMemberTable for: gossiper.
	self addMembers: 5 to: gossiper.
	table := gossiper protocol table.
	self
		assert: (table answerSynDigests: #(  ) complete: false) second
		equals: #(  ).
	self assert: (table answerSynDigests: #(  ) complete: true) second size equals: 6
]

{ #category : 'tests' }
GossipBoundedSynTest >> testAnObserverLearnsEveryMemberOfAClusterThatItsSynCanName [
	"An observer holds no entry of its own and is answered where it asks from. As long as its table fits a syn it asks with a complete one and is told everything it lacks, as many members to a datagram as there are room for."

	| observer node |
	network := GossipLoopbackNetwork clusterOf: 17 protocol: #scuttlebutt.
	network roundsTimes: 10.
	observer := TestGossiper new
		            address: #[ 10 0 0 200 ];
		            port: 4200;
		            protocolName: #scuttlebutt;
		            cluster: 'alpha';
		            yourself.
	30 timesRepeat: [
		node := network gossipers atRandom.
		network forgetDatagrams.
		node
			received: (observer encode: (observer protocol synMessageFrom: nil))
			from: observer localEndpoint.
		(network datagramsOfKind: #ack) do: [ :each |
			self assert: each second <= 1200.
			observer received: each third from: node localEndpoint ] ].
	self assert: observer memberEndpoints size equals: 17
]

{ #category : 'tests' }
GossipBoundedSynTest >> testEveryMemberIsNamedNowAndThen [

	| named |
	self addMembers: 60 to: gossiper.
	named := Set new.
	1 to: 200 do: [ :each |
		named addAll: (self namedIn: (self synOf: gossiper)) ].
	self assert: named size equals: 61
]

{ #category : 'tests' }
GossipBoundedSynTest >> testTheAnswerToASynThatNamesLessThanItHoldsHasNoDeltasForTheRest [
	"Through the protocol: a datagram that says it holds five members and names none is answered with what the receiver owes for what it was told, which is nothing, and a datagram that holds none and names none is answered with everything."

	| ack |
	network := GossipLoopbackNetwork clusterOf: 2 protocol: #scuttlebutt.
	gossiper := network gossipers first.
	gossiper
		received: '[2,''alpha'',''syn'',''10.0.9.9:4009'',[],5]'
		from: (GossipEndpoint address: #[ 10 0 9 9 ] port: 4009).
	ack := STON fromString: (network datagramsOfKind: #ack) last third.
	self assert: ack sixth equals: #(  ).
	network forgetDatagrams.
	gossiper
		received: '[2,''alpha'',''syn'',''10.0.9.9:4009'',[],0]'
		from: (GossipEndpoint address: #[ 10 0 9 9 ] port: 4009).
	ack := STON fromString: (network datagramsOfKind: #ack) last third.
	self assert: ack sixth size equals: 1.
	self assert: ack sixth first first equals: gossiper localEndpoint printString
]

{ #category : 'tests' }
GossipBoundedSynTest >> testTheDrawFollowsTheRandomOfTheGossiper [

	| draws |
	self addMembers: 60 to: gossiper.
	draws := (1 to: 8) collect: [ :seed |
		         gossiper random: (Random seed: seed).
		         self namedIn: (self synOf: gossiper) ].
	self assert: draws asSet size equals: 8.
	gossiper random: (Random seed: 5).
	self assert: (self namedIn: (self synOf: gossiper)) equals: (draws at: 5)
]
