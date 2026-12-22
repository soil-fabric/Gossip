"
Gossiper>>removeStateAt: what is deleted is read as absent and counts one version.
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
GossipRemoveStateTest >> newGossiper [

	^ TestGossiper new
		  address: #[ 10 0 0 1 ];
		  port: 4001;
		  cluster: 'alpha';
		  yourself
]

{ #category : 'tests' }
GossipRemoveStateTest >> testAKeyThatIsDeletedIsAbsentAndTheMemberCountsOneVersion [

	gossiper := self newGossiper.
	gossiper stateAt: 'a' put: 1.
	gossiper stateAt: 'b' put: 2.
	gossiper removeStateAt: 'a'.
	self
		assert: (gossiper
				 valueOfKey: 'a'
				 atMember: gossiper localEndpoint
				 ifAbsent: [ #absent ])
		equals: #absent.
	self assert: gossiper table ownState maxVersion equals: 3.
	self assert: gossiper table ownState numberOfTombstones equals: 1.
	self assert: (gossiper stateAt: 'b') equals: 2
]

{ #category : 'tests' }
GossipRemoveStateTest >> testAKeyThatIsNotThereOrDeletedAlreadyCountsNoVersion [

	gossiper := self newGossiper.
	gossiper stateAt: 'a' put: 1.
	gossiper removeStateAt: 'nothing'.
	gossiper removeStateAt: 'a'.
	gossiper removeStateAt: 'a'.
	self assert: gossiper table ownState maxVersion equals: 2.
	self assert: gossiper table ownState numberOfTombstones equals: 1
]
