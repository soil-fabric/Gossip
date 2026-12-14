"
An observer on the loopback network next to a cluster of more members than a syn can name. Its syn is incomplete by size, and it is in nobody's table, so nobody tells it of the members it does not name unless the answer to a syn of no sender takes it as complete: it learns every member and every key, and no datagram, the acks to it included, is over the budget.
"
Class {
	#name : 'GossipObserverLargeClusterTest',
	#superclass : 'TestCase',
	#instVars : [
		'network',
		'observer'
	],
	#category : 'Gossip-Tests',
	#package : 'Gossip-Tests'
}

{ #category : 'private' }
GossipObserverLargeClusterTest >> assertNoDatagramIsOverTheBudget [

	network datagrams do: [ :each |
		self assert: each second <= 1200 ].
	self assert: network datagrams size > 10
]

{ #category : 'private' }
GossipObserverLargeClusterTest >> clusterOf: aCount [

	network := GossipLoopbackNetwork clusterOf: aCount protocol: #scuttlebutt.
	self members do: [ :each | self writeKeysOf: each ].
	network roundsTimes: 60
]

{ #category : 'private' }
GossipObserverLargeClusterTest >> members [

	^ network gossipers reject: [ :each | each isKindOf: GossipObserver ]
]

{ #category : 'private' }
GossipObserverLargeClusterTest >> observerKnowsEverything [

	^ observer memberEndpoints size = self members size and: [
		  self members allSatisfy: [ :each |
			  (observer valuesWithKeyPrefix: '' atMember: each localEndpoint)
			  = (each valuesWithKeyPrefix: '' atMember: each localEndpoint) ] ]
]

{ #category : 'private' }
GossipObserverLargeClusterTest >> observerOn: aCluster [
	"Next to a cluster that has filled, asking two of its members."

	self clusterOf: aCluster.
	network forgetDatagrams.
	observer := network
		            addObserverNumber: 1
		            protocol: #scuttlebutt
		            seeds: ((self members first: 2) collect: #localEndpoint)
]

{ #category : 'private' }
GossipObserverLargeClusterTest >> roundsUntilTheObserverKnowsEverythingWithin: aLimit [
	"Whole rounds of the network, the observer's among them, until it does, or the limit plus one."

	| rounds |
	rounds := 0.
	[ rounds <= aLimit and: [ self observerKnowsEverything not ] ] whileTrue: [
		network roundsTimes: 1.
		rounds := rounds + 1 ].
	^ rounds
]

{ #category : 'tests' }
GossipObserverLargeClusterTest >> testAnAckToAnObserverOfFortyAtRestIsWithinTheBudget [
	"Not that it is empty: the syn of the observer names only some of the forty, and what it leaves out it is sent again, as if it did not know it."

	self observerOn: 40.
	self roundsUntilTheObserverKnowsEverythingWithin: 120.
	network forgetDatagrams.
	10 timesRepeat: [
		observer gossip.
		network deliverAll ].
	self assert: (network datagramsOfKind: #ack) size equals: 10.
	self assertNoDatagramIsOverTheBudget
]

{ #category : 'tests' }
GossipObserverLargeClusterTest >> testAnAckToAnObserverThatKnowsAllIsEmptyWhenItsSynNamesAll [
	"At seventeen members the syn names everything, the observer is up to date, and the ack carries neither a request nor a delta."

	self observerOn: 17.
	self roundsUntilTheObserverKnowsEverythingWithin: 120.
	network forgetDatagrams.
	5 timesRepeat: [
		observer gossip.
		network deliverAll ].
	(network datagramsOfKind: #ack) do: [ :each |
		self assert: ((STON fromString: each third) allSatisfy: [ :part |
				 part isString or: [ part isNumber or: [ part isEmpty ] ] ]) ]
]

{ #category : 'tests' }
GossipObserverLargeClusterTest >> testAnObserverLearnsAClusterOfFortyWithNoDatagramOverTheBudget [

	| rounds |
	self observerOn: 40.
	rounds := self roundsUntilTheObserverKnowsEverythingWithin: 120.
	self assert: rounds <= 120.
	self assert: observer memberEndpoints size equals: 40.
	self assertNoDatagramIsOverTheBudget.
	self assert: (network datagramsOfKind: #ack) size > 0
]

{ #category : 'tests' }
GossipObserverLargeClusterTest >> testAnObserverOfTwentyFiveMembersLearnsThemAll [

	self observerOn: 25.
	self assert: (self roundsUntilTheObserverKnowsEverythingWithin: 120) <= 120.
	self assertNoDatagramIsOverTheBudget
]

{ #category : 'tests' }
GossipObserverLargeClusterTest >> testAnObserverStaysOutOfEveryTable [

	self observerOn: 40.
	self roundsUntilTheObserverKnowsEverythingWithin: 120.
	self members do: [ :each |
		self deny: (each memberEndpoints includes: observer localEndpoint) ]
]

{ #category : 'tests' }
GossipObserverLargeClusterTest >> testTheSynOfAnObserverOfFortyMembersIsIncomplete [

	| syn |
	self observerOn: 40.
	self roundsUntilTheObserverKnowsEverythingWithin: 120.
	syn := (network datagramsOfKind: #syn) collect: [ :each |
		       STON fromString: each third ].
	self assert: (syn anySatisfy: [ :each | (each at: 5) size < each sixth ])
]

{ #category : 'private' }
GossipObserverLargeClusterTest >> writeKeysOf: aGossiper [

	1 to: 4 do: [ :each |
		aGossiper
			stateAt: 'database.' , aGossiper localEndpoint port printString , '.' , each printString
			put: 'primary' ]
]
