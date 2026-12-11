"
The format this package has always spoken: a message is a Smalltalk object, and what travels is its STON, class names and all.

This is an envelope and nothing more. The messages, the state and the way a datagram is handled stand as they were, and a datagram written here is byte for byte what the gossiper wrote before protocols could be chosen. It is the protocol a gossiper has until it is given another, so that nothing changes on the wire for an image that is not asked to.
"
Class {
	#name : 'GossipLegacyProtocol',
	#superclass : 'GossipProtocol',
	#category : 'Gossip',
	#package : 'Gossip'
}

{ #category : 'accessing' }
GossipLegacyProtocol class >> protocolName [

	^ #legacy
]

{ #category : 'testing' }
GossipLegacyProtocol >> acceptsListValues [

	^ true
]

{ #category : 'encoding' }
GossipLegacyProtocol >> encode: aGossipMessage [

	^ STON toString: aGossipMessage
]

{ #category : 'decoding' }
GossipLegacyProtocol >> receive: aString from: anEndpoint [

	gossiper
		receivedMessage: (STON fromString: aString)
		from: anEndpoint
]
