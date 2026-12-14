"
An observer that puts what it sends on a GossipLoopbackNetwork instead of a socket, as GossipLoopbackGossiper does for a member. It keeps its log lines rather than writing them.
"
Class {
	#name : 'GossipLoopbackObserver',
	#superclass : 'GossipObserver',
	#instVars : [
		'network',
		'loggedLines'
	],
	#category : 'Gossip-Tests',
	#package : 'Gossip-Tests'
}

{ #category : 'logging' }
GossipLoopbackObserver >> log: aString [

	loggedLines ifNil: [ loggedLines := OrderedCollection new ].
	loggedLines add: aString
]

{ #category : 'accessing' }
GossipLoopbackObserver >> network: aGossipLoopbackNetwork [

	network := aGossipLoopbackNetwork
]

{ #category : 'sending' }
GossipLoopbackObserver >> reply: aMessage to: anEndpoint [

	self transmit: (self encode: aMessage) to: anEndpoint
]

{ #category : 'sending' }
GossipLoopbackObserver >> sendMessage: aMessage to: anEndpoint [

	self transmit: (self encode: aMessage) to: anEndpoint
]

{ #category : 'sending' }
GossipLoopbackObserver >> transmit: aString to: anEndpoint [

	self traffic recordSent: aString size kind: (network kindOf: aString).
	network send: aString from: self localEndpoint to: anEndpoint
]
