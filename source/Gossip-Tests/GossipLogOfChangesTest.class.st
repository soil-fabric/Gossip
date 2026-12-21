"
What the log says when a member is heard of, comes back or announces a value, and what it does not say when nothing happens.

Two gossipers on the loopback network, the near one a TestGossiper that keeps what it logs. How a change is put into words is GossipChangeWordingTest, and that a repeated value, a heartbeat alone and a change of a value are said or left unsaid is GossipMemberTableTest; here it is the events of the member itself.
"
Class {
	#name : 'GossipLogOfChangesTest',
	#superclass : 'TestCase',
	#instVars : [
		'network',
		'here',
		'there'
	],
	#category : 'Gossip-Tests',
	#package : 'Gossip-Tests'
}

{ #category : 'running' }
GossipLogOfChangesTest >> logged [

	^ here loggedLines
]

{ #category : 'running' }
GossipLogOfChangesTest >> loggedSince: aMark [

	^ here loggedLines allButFirst: aMark
]

{ #category : 'running' }
GossipLogOfChangesTest >> meet [
	"One round of the near one, answered."

	here gossip.
	network deliverAll
]

{ #category : 'running' }
GossipLogOfChangesTest >> setUp [

	super setUp.
	network := GossipLoopbackNetwork new.
	here := network addGossiperNumber: 1 protocol: #scuttlebutt.
	there := network addGossiperNumber: 2 protocol: #scuttlebutt.
	here seedNodes: { there localEndpoint }.
	there seedNodes: { here localEndpoint }
]

{ #category : 'tests' }
GossipLogOfChangesTest >> testANewMemberIsSaidOnce [
	"Hearing of a member is an event. Hearing of it again is not."

	| mark |
	self meet.
	self assert: (self logged anySatisfy: [ :each |
			 each includesSubstring: 'new endpoint ' ]).
	mark := self logged size.
	self meet.
	self assertEmpty: (self loggedSince: mark)
]

{ #category : 'tests' }
GossipLogOfChangesTest >> testANewValueIsAnnounced [
	"A key this image has never held for that member. There is nothing to compare it
	with, so it is announced rather than reported as a change."

	there stateAt: 'type' put: #base.
	self meet.
	self assert: (self logged anySatisfy: [ :each |
			 each includesSubstring: 'announces type' ])
]

{ #category : 'tests' }
GossipLogOfChangesTest >> testARestartIsSaidAsARestart [
	"Not the same event as meeting a member for the first time, although by the time
	the state has been replaced the two look alike. On a deploy this is the line that
	says what happened."

	| mark |
	self meet.
	mark := self logged size.
	there restart.
	there stateAt: 'after' put: 'the restart'.
	there gossip.
	network deliverAll.
	self assert: ((self loggedSince: mark) anySatisfy: [ :each |
			 each includesSubstring: 'restarted' ])
]
