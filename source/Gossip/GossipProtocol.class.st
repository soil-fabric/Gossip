"
How one gossiper puts its messages on the wire and reads them off again, and what it builds a round out of.

A gossiper keeps the transport (the socket, the simulated network), the loop, the seeds, whom it talks to, the clock, the log and the counters. What it says and how is a protocol, held by the gossiper and chosen by name before it starts: #legacy, the format this package has always spoken, or #scuttlebutt, the plain-data format with a header. The two are different answers to the same questions, which is why this is an object the gossiper holds rather than a subclass of it - the transport is a second axis, and it already exists twice (Gossiper over UDP, DevsGossiper over the simulated network).

In this step the protocols differ in the wire format alone. Both build, and process, the same messages over the same state, which is the gossiper's own (Gossiper>>endpoints) and what Rhizome reads. A later protocol that changes the digest or the delta owns more of it.

A protocol belongs to one gossiper; it asks it for the cluster, the log and the counters.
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

{ #category : 'accessing' }
GossipProtocol >> checkValue: aValue ofKey: aKey [
	"Called when a key is written, before anything is stored. A protocol that cannot
	carry every value says so here, to the writer, rather than at the first send.
	Nothing to say, by default."

	^ self
]

{ #category : 'encoding' }
GossipProtocol >> encode: aGossipMessage [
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

{ #category : 'accessing' }
GossipProtocol >> name [

	^ self class protocolName
]

{ #category : 'instance creation' }
GossipProtocol >> newSynMessageFrom: aSenderOrNil digests: aCollection [
	"The message that opens a round. A sender of nil asks to be answered where the
	syn came from, which is how a GossipObserver asks."

	^ GossipSynMessage new
		  sender: aSenderOrNil;
		  digests: aCollection;
		  yourself
]

{ #category : 'decoding' }
GossipProtocol >> receive: aString from: anEndpoint [
	"One datagram, read and handed to the gossiper as a message
	(Gossiper>>receivedMessage:from:), or thrown away."

	^ self subclassResponsibility
]
