"
What happens in the window while a cluster changes over: a gossiper that speaks the legacy protocol and one that speaks scuttlebutt do not understand each other, and the second says so once. There is no translation between the two; the stage changes over together.
"

Class {
	#name : 'GossipMixedProtocolTest',
	#superclass : 'TestCase',
	#instVars : [
		'legacy',
		'plain',
		'another'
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
	another ifNotNil: [ :each | each stop ].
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
	self deny: (plain knowsMember: legacy localEndpoint)
]

{ #category : 'tests' }
GossipMixedProtocolTest >> testTheOldImageCountsADatagramOfTheNewOnesAsUnreadableAndKeepsRunning [
	"The other direction of the window: the old image reads the plain format as a
	message that it does not understand, counts it and logs it, and goes on. Nothing
	stops its receive loop, and it takes no part of the datagram for state."

	10 timesRepeat: [
		plain gossip.
		20 milliSeconds wait ].
	50 timesRepeat: [
		(legacy trafficSnapshot at: 'dropped.unreadable') >= 10 ifFalse: [
			20 milliSeconds wait ] ].
	self assert: (legacy trafficSnapshot at: 'dropped.unreadable') >= 10.
	self assert: (legacy trafficSnapshot at: 'dropped.foreign') equals: 0.
	self assert: (legacy loggedLines anySatisfy: [ :each |
			 each includesSubstring: 'could not read a datagram' ]).
	self deny: (legacy knowsMember: plain localEndpoint)
]

{ #category : 'tests' }
GossipMixedProtocolTest >> testTheOldImageStillAnswersItsOwnProtocolAfterwards [
	"After a run of datagrams it cannot read, a peer that speaks its own protocol
	is still heard and answered."

	10 timesRepeat: [
		plain gossip.
		20 milliSeconds wait ].
	50 timesRepeat: [
		(legacy trafficSnapshot at: 'dropped.unreadable') >= 10 ifFalse: [
			20 milliSeconds wait ] ].
	another := self newGossiperOnPort: 9163 protocol: #legacy.
	another seedNodes: { legacy localEndpoint }.
	another stateAt: 'service.meta' put: '10.0.0.3:81'.
	legacy seedNodes: { another localEndpoint }.
	10 timesRepeat: [
		another gossip.
		legacy gossip.
		20 milliSeconds wait ].
	50 timesRepeat: [
		(legacy knowsMember: another localEndpoint) ifFalse: [
			20 milliSeconds wait ] ].
	self assert: (legacy knowsMember: another localEndpoint).
	self assert: (another knowsMember: legacy localEndpoint)
]
