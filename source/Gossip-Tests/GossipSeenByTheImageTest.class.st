"
Who stamps what a gossiper has seen, and with which clock. Two gossipers on the loopback network, each with a clock of its own: the moment a member was last seen is the moment of the image that saw it, never one that travelled with it.

The rest of what last seen means (a moved heartbeat stamps, the same state repeated does not, a member never heard of has none) is GossipMemberTableTest and GossipProtocolReadersTest.
"
Class {
	#name : 'GossipSeenByTheImageTest',
	#superclass : 'TestCase',
	#instVars : [
		'network',
		'here',
		'there',
		'hereClock'
	],
	#category : 'Gossip-Tests',
	#package : 'Gossip-Tests'
}

{ #category : 'running' }
GossipSeenByTheImageTest >> setUp [

	super setUp.
	network := GossipLoopbackNetwork new.
	here := network addGossiperNumber: 1 protocol: #scuttlebutt.
	there := network addGossiperNumber: 2 protocol: #scuttlebutt.
	hereClock := GossipManualClock from: (DateAndTime year: 2026 month: 12 day: 21).
	here clock: hereClock.
	there clock: (GossipManualClock from: (DateAndTime year: 1999 month: 1 day: 1)).
	here seedNodes: { there localEndpoint }.
	there seedNodes: { here localEndpoint }
]

{ #category : 'tests' }
GossipSeenByTheImageTest >> testGossipingStampsTheLocalEntry [
	"Every member gets the same kind of answer, this image included."

	here seedNodes: { here localEndpoint }.
	here gossip.
	self
		assert: (here lastSeenOfMember: here localEndpoint)
		equals: hereClock now
]

{ #category : 'tests' }
GossipSeenByTheImageTest >> testTheTimestampComesFromTheSeeingImage [
	"It is stamped by the image that saw it, with its own clock - which is also why
	it is never part of what travels. The far one's clock stands in 1999."

	here gossip.
	network deliverAll.
	self
		assert: (here lastSeenOfMember: there localEndpoint)
		equals: hereClock now
]
