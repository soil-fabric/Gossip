"
A gossiper that keeps the messages it has read instead of acting on them, with where each came from. What it logs it keeps as TestGossiper does. It is what a test reads a datagram with: what was thrown away is not in it, and what was read is there as the objects a protocol made of it.
"

Class {
	#name : 'GossipMessageKeepingGossiper',
	#superclass : 'TestGossiper',
	#instVars : [
		'readMessages'
	],
	#category : 'Gossip-Tests',
	#package : 'Gossip-Tests'
}

{ #category : 'initialization' }
GossipMessageKeepingGossiper >> initialize [

	super initialize.
	readMessages := OrderedCollection new
]

{ #category : 'accessing' }
GossipMessageKeepingGossiper >> readMessages [
	"Associations from the endpoint a datagram came from to the message it was."

	^ readMessages
]

{ #category : 'gossiping' }
GossipMessageKeepingGossiper >> receivedMessage: aMessage from: anEndpoint [

	readMessages add: anEndpoint -> aMessage
]
