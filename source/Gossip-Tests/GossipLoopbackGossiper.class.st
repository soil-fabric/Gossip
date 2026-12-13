"
A gossiper that puts what it sends on a GossipLoopbackNetwork instead of a socket. What it logs it keeps, as TestGossiper does.
"
Class {
	#name : 'GossipLoopbackGossiper',
	#superclass : 'TestGossiper',
	#instVars : [
		'network'
	],
	#category : 'Gossip-Tests',
	#package : 'Gossip-Tests'
}

{ #category : 'accessing' }
GossipLoopbackGossiper >> network: aGossipLoopbackNetwork [

	network := aGossipLoopbackNetwork
]

{ #category : 'sending' }
GossipLoopbackGossiper >> reply: aMessage to: anEndpoint [

	self transmit: (self encode: aMessage) to: anEndpoint
]

{ #category : 'sending' }
GossipLoopbackGossiper >> sendMessage: aMessage to: anEndpoint [

	self transmit: (self encode: aMessage) to: anEndpoint
]

{ #category : 'sending' }
GossipLoopbackGossiper >> transmit: aString to: anEndpoint [

	self traffic recordSent: aString size kind: (network kindOf: aString).
	network send: aString from: self localEndpoint to: anEndpoint
]
