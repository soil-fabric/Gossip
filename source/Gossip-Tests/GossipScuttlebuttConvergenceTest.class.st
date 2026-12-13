"
GossipProtocolConvergenceTest for the scuttlebutt protocol. What is also checked here is that the format is the smaller one.
"

Class {
	#name : 'GossipScuttlebuttConvergenceTest',
	#superclass : 'GossipProtocolConvergenceTest',
	#category : 'Gossip-Tests',
	#package : 'Gossip-Tests'
}

{ #category : 'accessing' }
GossipScuttlebuttConvergenceTest >> protocolName [

	^ #scuttlebutt
]

{ #category : 'tests' }
GossipScuttlebuttConvergenceTest >> testItIsSmallerOnTheWireThanTheOtherProtocol [
	"The reason for the format. The same cluster, the same keys, the two protocols."

	| plain old |
	plain := GossipLoopbackNetwork clusterOf: 3 protocol: #scuttlebutt.
	old := GossipLoopbackNetwork clusterOf: 3 protocol: #legacy.
	{ plain. old } do: [ :each | each roundsTimes: 5 ].
	self
		assert: (plain sizesOfKind: #syn) first
		< (old sizesOfKind: #syn) first
]
