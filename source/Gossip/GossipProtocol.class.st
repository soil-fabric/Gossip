"
How one gossiper puts its messages on the wire and reads them off again, what it builds a round out of, and what it keeps of the members: a protocol.

A gossiper keeps the transport (the socket, the simulated network), the loop, the seeds, whom it talks to, the clock, the log and the counters. What it says and how is a protocol, held by the gossiper and chosen by name before it starts: #legacy, the format this package has always spoken, or #scuttlebutt, the plain-data format with a header and a model of its own. The two are different answers to the same questions, which is why this is an object the gossiper holds rather than a subclass of it - the transport is a second axis, and it already exists twice (Gossiper over UDP, DevsGossiper over the simulated network).

The protocol owns the model of the members and the comparison that keeps it level with the others. The legacy protocol works on the objects of the first model, which the gossiper holds for it (Gossiper>>endpoints) and which are its messages as well; the scuttlebutt protocol works on plain arrays, and its messages are arrays. A message is whatever the protocol makes of a datagram or builds for one: the gossiper hands it from the one to the other (#receive:from:, #process:from:, #encode:) and never looks into it.

What Rhizome reads is asked of the gossiper (Gossiper>>memberEndpoints and the other readers), which asks the protocol, so that the answers are the same whichever is spoken. What is written of this image's own state goes through #writeOwnKey:value:, #removeOwnKey: and #beat, and what the test writer leaves behind through #recordMember:values:seenAt:.

A protocol belongs to one gossiper; it asks it for the cluster, the clock, the log and the counters.
"
Class {
	#name : 'GossipProtocol',
	#superclass : 'Object',
	#instVars : [
		'gossiper'
	],
	#category : 'Gossip',
	#package : 'Gossip'
}

{ #category : 'instance creation' }
GossipProtocol class >> named: aName [
	"A new protocol of this name, for a gossiper to hold. An unknown name is an
	error here, at the moment it is chosen, and not at the first datagram."

	aName isString ifFalse: [
		^ self error: 'a gossip protocol is named by a symbol, not ' , aName printString ].
	^ (self allSubclasses
		   detect: [ :each | each protocolName = aName asSymbol ]
		   ifNone: [
			   ^ self error: 'unknown gossip protocol ' , aName printString
				   , ', known: ' , self names printString ]) new
]

{ #category : 'accessing' }
GossipProtocol class >> names [
	"What can be chosen, in alphabetical order."

	^ (self allSubclasses
		   collect: [ :each | each protocolName ]
		   thenSelect: [ :each | each notNil ]) sorted
]

{ #category : 'accessing' }
GossipProtocol class >> protocolName [
	"The name a protocol is chosen by. Nil for one that cannot be chosen, such as
	this abstract one."

	^ nil
]

{ #category : 'testing' }
GossipProtocol >> acceptsListValues [
	"Whether a GossipListValue may be a value of a key, for this protocol."

	^ self subclassResponsibility
]

{ #category : 'gossiping' }
GossipProtocol >> beat [
	"This image speaks: its own heartbeat moves, and it is seen at this moment."

	^ self subclassResponsibility
]

{ #category : 'testing' }
GossipProtocol >> canRemoveKeys [
	"Whether a key of this image's own state can be deleted for good, so that the others stop reading it, for this protocol."

	^ self subclassResponsibility
]

{ #category : 'accessing' }
GossipProtocol >> checkValue: aValue ofKey: aKey [
	"Called when a key is written, before anything is stored. A protocol that cannot
	carry every value says so here, to the writer, rather than at the first send.
	Nothing to say, by default."

	^ self
]

{ #category : 'gossiping' }
GossipProtocol >> clearTombstones [
	"Called every round: what a deletion has left is cleared away once its grace period is over. A protocol that cannot delete has nothing."

	^ self
]

{ #category : 'encoding' }
GossipProtocol >> encode: aMessage [
	"The datagram for a message: a String."

	^ self subclassResponsibility
]

{ #category : 'accessing' }
GossipProtocol >> gossiper [

	^ gossiper
]

{ #category : 'accessing' }
GossipProtocol >> gossiper: aGossiper [

	gossiper := aGossiper
]

{ #category : 'reading members' }
GossipProtocol >> knowsMember: aGossipEndpoint [

	^ self subclassResponsibility
]

{ #category : 'reading members' }
GossipProtocol >> lastSeenOfMember: aGossipEndpoint [

	^ self subclassResponsibility
]

{ #category : 'accessing' }
GossipProtocol >> localEndpointState [
	"The state of this image in the model of the legacy protocol. A protocol with a
	model of its own has none."

	^ self subclassResponsibility
]

{ #category : 'reading members' }
GossipProtocol >> memberEndpoints [

	^ self subclassResponsibility
]

{ #category : 'accessing' }
GossipProtocol >> name [

	^ self class protocolName
]

{ #category : 'accessing' }
GossipProtocol >> ownValueOfKey: aString [
	"What this image says under that key; a key it has not written is an error."

	^ self subclassResponsibility
]

{ #category : 'decoding' }
GossipProtocol >> process: aMessage from: anEndpoint [
	"What a message read from a datagram makes this image do: answer it, or learn
	from it. anEndpoint is where the datagram came from."

	^ self subclassResponsibility
]

{ #category : 'decoding' }
GossipProtocol >> receive: aString from: anEndpoint [
	"One datagram, read and handed to the gossiper as a message
	(Gossiper>>receivedMessage:from:), or thrown away."

	^ self subclassResponsibility
]

{ #category : 'test support' }
GossipProtocol >> recordMember: aGossipEndpoint values: aDictionary seenAt: aDateAndTimeOrNil [

	^ self subclassResponsibility
]

{ #category : 'gossiping' }
GossipProtocol >> removeOwnKey: aString [
	"This image stops saying anything under that key, and the others are told. Nothing happens for a key that is not there."

	^ self subclassResponsibility
]

{ #category : 'gossiping' }
GossipProtocol >> restart [
	"What a restart does to the model: whatever was learned is gone."

	^ self subclassResponsibility
]

{ #category : 'gossiping' }
GossipProtocol >> synMessageFrom: aSenderOrNil [
	"The message that opens a round, with the digests of what is held. A sender of
	nil asks to be answered where the syn came from, which is how a GossipObserver
	asks."

	^ self subclassResponsibility
]

{ #category : 'encoding' }
GossipProtocol >> trafficKindOf: aMessage [
	"The kind a message is counted under in GossipTraffic: #syn, #ack or #ack2."

	^ self subclassResponsibility
]

{ #category : 'reading members' }
GossipProtocol >> valueOfKey: aString atMember: aGossipEndpoint ifAbsent: aBlock [

	^ self subclassResponsibility
]

{ #category : 'reading members' }
GossipProtocol >> valuesWithKeyPrefix: aString atMember: aGossipEndpoint [

	^ self subclassResponsibility
]

{ #category : 'test support' }
GossipProtocol >> versionOfKey: aString atMember: aGossipEndpoint [

	^ self subclassResponsibility
]

{ #category : 'gossiping' }
GossipProtocol >> writeOwnKey: aString value: anObject [
	"This image says something under that key, from now on."

	^ self subclassResponsibility
]
