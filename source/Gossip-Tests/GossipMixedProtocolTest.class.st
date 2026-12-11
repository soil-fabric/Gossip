"
What happens in the window while a cluster changes over: a gossiper that speaks the legacy protocol and one that speaks scuttlebutt do not understand each other, and the second says so once. There is no translation between the two; the stage changes over together.
"

Class {
	#name : 'GossipMixedProtocolTest',
	#superclass : 'TestCase',
	#instVars : [
		'legacy',
		'plain'
	],
	#category : 'Gossip-Tests',
	#package : 'Gossip-Tests'
}

{ #category : 'private' }
GossipMixedProtocolTest >> newGossiperOnPort: anInteger protocol: aName [

	| gossiper |
	gossiper := TestGossiper new
		            address: #[ 127 0 0 1 ];
		            port: anInteger;
		            protocolName: aName;
		            cluster: 'alpha';
		            yourself.
	gossiper server run.
	^ gossiper
]

{ #category : 'running' }
GossipMixedProtocolTest >> setUp [

	super setUp.
	legacy := self newGossiperOnPort: 9161 protocol: #legacy.
	plain := self newGossiperOnPort: 9162 protocol: #scuttlebutt.
	legacy seedNodes: { plain localEndpoint }.
	plain seedNodes: { legacy localEndpoint }.
	legacy stateAt: 'service.base' put: '10.0.0.1:80'
]

{ #category : 'running' }
GossipMixedProtocolTest >> tearDown [

	legacy stop.
	plain stop.
	super tearDown
]

{ #category : 'tests' }
GossipMixedProtocolTest >> testTheNewImageDropsTheOldOnesDatagramsAndSaysItOnce [

	| lines |
	10 timesRepeat: [
		legacy gossip.
		20 milliSeconds wait ].
	50 timesRepeat: [
		(plain trafficSnapshot at: 'dropped.foreign') >= 10 ifFalse: [
			20 milliSeconds wait ] ].
	self assert: (plain trafficSnapshot at: 'dropped.foreign') >= 10.
	lines := plain loggedLines select: [ :each |
		         each includesSubstring: 'dropped a datagram' ].
	self assert: lines size equals: 1.
	self deny: (plain endpoints includesKey: legacy localEndpoint)
]
