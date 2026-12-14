"
What a cluster of the scuttlebutt protocol sends when its members have more to tell than a datagram takes: no ack and no ack2 is over the budget, a member that has more than a datagram takes gets it over several rounds, a large entry does not keep the others from arriving, and everybody ends up with everything. The syn has no budget in this test; it is a few members' digests.
"
Class {
	#name : 'GossipBoundedDatagramsTest',
	#superclass : 'TestCase',
	#instVars : [
		'network'
	],
	#category : 'Gossip-Tests',
	#package : 'Gossip-Tests'
}

{ #category : 'private' }
GossipBoundedDatagramsTest >> everyoneHasEverything [
	"Whether every gossiper holds, for every other, every key with its value."

	^ network gossipers allSatisfy: [ :reader |
		  network gossipers allSatisfy: [ :writer |
			  writer == reader or: [
				  (reader valuesWithKeyPrefix: '' atMember: writer localEndpoint)
				  = (writer valuesWithKeyPrefix: '' atMember: writer localEndpoint) ] ] ]
]

{ #category : 'private' }
GossipBoundedDatagramsTest >> oversizeOfKind: aSymbol [

	^ (network datagramsOfKind: aSymbol) count: [ :each |
		  each second > network gossipers first budget ]
]

{ #category : 'private' }
GossipBoundedDatagramsTest >> roundsUntilEveryoneHasEverything: aLimit [
	"How many rounds it took, or the limit plus one."

	| rounds |
	rounds := 0.
	[ rounds <= aLimit and: [ self everyoneHasEverything not ] ] whileTrue: [
		network roundsTimes: 1.
		rounds := rounds + 1 ].
	^ rounds
]

{ #category : 'tests' }
GossipBoundedDatagramsTest >> testALargeEntryDoesNotKeepTheOthersFromArriving [

	| rounds big |
	network := GossipLoopbackNetwork clusterOf: 6 protocol: #scuttlebutt.
	big := network gossipers first budget - (network gossipers first protocol
		        sizeOfAckCarryingKey: 'big'
		        value: '').
	network gossipers first stateAt: 'big' put: (String new: big withAll: $B).
	self writeEntriesTimes: 5 valueSize: 30.
	rounds := self roundsUntilEveryoneHasEverything: 150.
	self assert: rounds <= 150.
	self assert: (self oversizeOfKind: #ack2) equals: 0.
	self assert: (self oversizeOfKind: #ack) equals: 0
]

{ #category : 'tests' }
GossipBoundedDatagramsTest >> testAMemberWithMoreThanADatagramTakesIsHandedOverInPieces [

	| rounds sizes |
	network := GossipLoopbackNetwork clusterOf: 2 protocol: #scuttlebutt.
	1 to: 80 do: [ :each |
		network gossipers first
			stateAt: 'data.' , each printString
			put: (String new: 60 withAll: $x) ].
	rounds := self roundsUntilEveryoneHasEverything: 30.
	self assert: rounds <= 30.
	self assert: rounds > 2.
	sizes := (network datagramsOfKind: #ack2) collect: #second.
	self assert: sizes max <= 1200.
	self assert: sizes max > 900.
	self assert: (self oversizeOfKind: #ack) equals: 0
]

{ #category : 'tests' }
GossipBoundedDatagramsTest >> testNoAckAndNoAck2IsOverTheBudgetAndEveryoneEndsUpWithEverything [

	| rounds |
	network := GossipLoopbackNetwork clusterOf: 8 protocol: #scuttlebutt.
	self writeEntriesTimes: 15 valueSize: 40.
	rounds := self roundsUntilEveryoneHasEverything: 150.
	self assert: rounds <= 150.
	self assert: (self oversizeOfKind: #ack) equals: 0.
	self assert: (self oversizeOfKind: #ack2) equals: 0.
	self assert: ((network datagramsOfKind: #ack2) collect: #second) max > 1000
]

{ #category : 'tests' }
GossipBoundedDatagramsTest >> testTheBudgetOfTheGossiperIsTheOneThatIsKept [

	| rounds |
	network := GossipLoopbackNetwork clusterOf: 4 protocol: #scuttlebutt.
	network gossipers do: [ :each | each budget: 500 ].
	self writeEntriesTimes: 8 valueSize: 30.
	rounds := self roundsUntilEveryoneHasEverything: 150.
	self assert: rounds <= 150.
	network datagrams do: [ :each |
		each first = #syn ifFalse: [ self assert: each second <= 500 ] ].
	self assert: ((network datagramsOfKind: #ack2) collect: #second) max > 400
]

{ #category : 'private' }
GossipBoundedDatagramsTest >> writeEntriesTimes: aCount valueSize: aSize [
	"Every gossiper writes that many entries."

	network gossipers withIndexDo: [ :gossiper :index |
		1 to: aCount do: [ :each |
			gossiper
				stateAt: 'data.' , each printString
				put: (String new: aSize withAll: (Character value: 96 + index)) ] ]
]
