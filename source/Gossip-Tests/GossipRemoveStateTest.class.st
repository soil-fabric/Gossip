"
Gossiper>>removeStateAt: for both protocols: the scuttlebutt protocol deletes, the legacy protocol says it cannot and signals, and what the legacy protocol sends is not touched by any of it.
"
Class {
	#name : 'GossipRemoveStateTest',
	#superclass : 'TestCase',
	#instVars : [
		'gossiper'
	],
	#category : 'Gossip-Tests',
	#package : 'Gossip-Tests'
}

{ #category : 'running' }
GossipRemoveStateTest >> newGossiper: aProtocolName [

	^ TestGossiper new
		  address: #[ 10 0 0 1 ];
		  port: 4001;
		  protocolName: aProtocolName;
		  cluster: 'alpha';
		  yourself
]

{ #category : 'tests' }
GossipRemoveStateTest >> testAKeyThatIsDeletedIsAbsentAndTheMemberCountsOneVersion [

	gossiper := self newGossiper: #scuttlebutt.
	gossiper stateAt: 'a' put: 1.
	gossiper stateAt: 'b' put: 2.
	gossiper removeStateAt: 'a'.
	self
		assert: (gossiper
				 valueOfKey: 'a'
				 atMember: gossiper localEndpoint
				 ifAbsent: [ #absent ])
		equals: #absent.
	self assert: gossiper protocol table ownState maxVersion equals: 3.
	self assert: gossiper protocol table ownState numberOfTombstones equals: 1.
	self assert: (gossiper stateAt: 'b') equals: 2
]

{ #category : 'tests' }
GossipRemoveStateTest >> testAKeyThatIsNotThereOrDeletedAlreadyCountsNoVersion [

	gossiper := self newGossiper: #scuttlebutt.
	gossiper stateAt: 'a' put: 1.
	gossiper removeStateAt: 'nothing'.
	gossiper removeStateAt: 'a'.
	gossiper removeStateAt: 'a'.
	self assert: gossiper protocol table ownState maxVersion equals: 2.
	self assert: gossiper protocol table ownState numberOfTombstones equals: 1
]

{ #category : 'tests' }
GossipRemoveStateTest >> testTheLegacyProtocolCannotDeleteAndSignals [

	gossiper := self newGossiper: #legacy.
	gossiper stateAt: 'a' put: 1.
	self deny: gossiper protocol canRemoveKeys.
	self should: [ gossiper removeStateAt: 'a' ] raise: Error.
	self assert: (gossiper stateAt: 'a') equals: 1
]

{ #category : 'tests' }
GossipRemoveStateTest >> testTheScuttlebuttProtocolSaysItCanDelete [

	self assert: (self newGossiper: #scuttlebutt) protocol canRemoveKeys
]
