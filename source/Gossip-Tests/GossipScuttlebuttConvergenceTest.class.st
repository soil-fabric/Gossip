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
	"The reason for the format. The same exchange, the same state, the two formats."

	| plain old |
	self roundsUntil: [ (self valueOf: 'service.base' at: b from: a) notNil ].
	plain := (a encode: (a protocol
			           newSynMessageFrom: a localEndpoint
			           digests: a endpoints digests)) size.
	old := (STON toString: (GossipSynMessage new
			          sender: a localEndpoint;
			          digests: a endpoints digests;
			          yourself)) size.
	self assert: plain < old
]
