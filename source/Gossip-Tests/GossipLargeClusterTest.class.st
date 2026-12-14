"
A cluster of forty members of the scuttlebutt protocol on the loopback network, each with several keys: more than a syn can name, so that the syn is incomplete, and more than a datagram can carry of any member's state at once. No datagram of any kind is over the budget while the cluster fills, while a new member joins that only two members know of, and while a member restarts; and everyone ends up knowing everything.
"
Class {
	#name : 'GossipLargeClusterTest',
	#superclass : 'TestCase',
	#instVars : [
		'network'
	],
	#category : 'Gossip-Tests',
	#package : 'Gossip-Tests'
}

{ #category : 'private' }
GossipLargeClusterTest >> addNewMember [
	"The forty-first, which knows two members as its seeds and is known to none."

	| new |
	new := network addGossiperNumber: 41 protocol: #scuttlebutt.
	self writeKeysOf: new.
	new seedNodes: (((network gossipers reject: [ :each | each == new ]) first: 2)
			 collect: #localEndpoint).
	^ new
]

{ #category : 'private' }
GossipLargeClusterTest >> assertNoDatagramIsOverTheBudget [

	network datagrams do: [ :each |
		self assert: each second <= 1200 ].
	self assert: network datagrams size > 100
]

{ #category : 'private' }
GossipLargeClusterTest >> everyoneKnows: aGossiper [
	"Whether every other member holds all of what that one says."

	^ network gossipers allSatisfy: [ :reader |
		  reader == aGossiper or: [
			  (reader valuesWithKeyPrefix: '' atMember: aGossiper localEndpoint)
			  = (aGossiper valuesWithKeyPrefix: '' atMember: aGossiper localEndpoint) ] ]
]

{ #category : 'private' }
GossipLargeClusterTest >> everyoneKnowsEverything [

	^ network gossipers allSatisfy: [ :reader |
		  network gossipers allSatisfy: [ :writer |
			  writer == reader or: [
				  (reader valuesWithKeyPrefix: '' atMember: writer localEndpoint)
				  = (writer valuesWithKeyPrefix: '' atMember: writer localEndpoint) ] ] ]
]

{ #category : 'private' }
GossipLargeClusterTest >> knowsEveryone: aGossiper [

	^ network gossipers allSatisfy: [ :writer |
		  writer == aGossiper or: [
			  (aGossiper valuesWithKeyPrefix: '' atMember: writer localEndpoint)
			  = (writer valuesWithKeyPrefix: '' atMember: writer localEndpoint) ] ]
]

{ #category : 'private' }
GossipLargeClusterTest >> roundsUntil: aBlock limit: aLimit [
	"How many rounds until the block says yes, or the limit plus one."

	| rounds |
	rounds := 0.
	[ rounds <= aLimit and: [ aBlock value not ] ] whileTrue: [
		network roundsTimes: 1.
		rounds := rounds + 1 ].
	^ rounds
]

{ #category : 'running' }
GossipLargeClusterTest >> setUp [

	super setUp.
	network := GossipLoopbackNetwork clusterOf: 40 protocol: #scuttlebutt.
	network gossipers do: [ :each | self writeKeysOf: each ]
]

{ #category : 'tests' }
GossipLargeClusterTest >> testAClusterOfFortyFillsWithNoDatagramOverTheBudgetAndASynThatIsIncomplete [

	| rounds incomplete |
	rounds := self roundsUntil: [ self everyoneKnowsEverything ] limit: 60.
	self assert: rounds <= 60.
	self assertNoDatagramIsOverTheBudget.
	incomplete := (network datagramsOfKind: #syn) count: [ :each |
		              | syn |
		              syn := STON fromString: each third.
		              (syn at: 5) size < syn sixth ].
	self assert: incomplete > 0.
	(network datagramsOfKind: #syn) do: [ :each |
		self assert: (STON fromString: each third) sixth <= 40 ]
]

{ #category : 'tests' }
GossipLargeClusterTest >> testAMemberThatRestartsIsSeenAsANewIncarnationByAll [

	| restarting rounds |
	self roundsUntil: [ self everyoneKnowsEverything ] limit: 200.
	network forgetDatagrams.
	restarting := network gossipers at: 7.
	restarting restart.
	self writeKeysOf: restarting.
	restarting stateAt: 'service.after' put: 'after the restart'.
	rounds := self roundsUntil: [ self everyoneKnows: restarting ] limit: 40.
	self assert: rounds <= 40.
	self assertNoDatagramIsOverTheBudget.
	network gossipers do: [ :each |
		each == restarting ifFalse: [
			self
				assert: (each
						 valueOfKey: 'service.after'
						 atMember: restarting localEndpoint
						 ifAbsent: [ nil ])
				equals: 'after the restart' ] ]
]

{ #category : 'tests' }
GossipLargeClusterTest >> testANewMemberBecomesKnownToAllAndKnowsAll [

	| new learned rounds |
	self roundsUntil: [ self everyoneKnowsEverything ] limit: 200.
	network forgetDatagrams.
	new := self addNewMember.
	learned := self roundsUntil: [ self everyoneKnows: new ] limit: 40.
	rounds := self roundsUntil: [ self knowsEveryone: new ] limit: 40.
	self assert: learned <= 40.
	self assert: learned + rounds <= 40.
	self assert: self everyoneKnowsEverything.
	self assertNoDatagramIsOverTheBudget
]

{ #category : 'private' }
GossipLargeClusterTest >> writeKeysOf: aGossiper [
	"Seven keys: what a member says of itself and four more, the size of a database key."

	1 to: 4 do: [ :each |
		aGossiper
			stateAt: 'database.' , aGossiper localEndpoint port printString , '.' , each printString
			put: 'primary' ]
]
