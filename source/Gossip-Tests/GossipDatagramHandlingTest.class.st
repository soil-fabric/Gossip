"
That one datagram cannot end the receive loop, and that the buffer is not the thing deciding a message is too big.

What is exercised is the handling of one datagram, through the server and without a socket. The datagram sizes the protocol itself keeps to are GossipBoundedDatagramsTest and GossipPackerTest; what the format does with an unreadable one is GossipScuttlebuttFormatTest. Here it is what the server does around that: a datagram that fills the buffer is a prefix, and is not parsed at all; one that does not parse ends nothing; one that does is passed on.
"
Class {
	#name : 'GossipDatagramHandlingTest',
	#superclass : 'TestCase',
	#instVars : [
		'gossiper',
		'server',
		'from'
	],
	#category : 'Gossip-Tests',
	#package : 'Gossip-Tests'
}

{ #category : 'running' }
GossipDatagramHandlingTest >> setUp [

	super setUp.
	gossiper := TestGossiper new
		            address: #[ 127 0 0 1 ];
		            port: 9001;
		            yourself.
	server := GossipServer new
		          port: 9001;
		          gossiper: gossiper;
		          yourself.
	from := GossipEndpoint address: #[ 127 0 0 1 ] port: 9002
]

{ #category : 'tests' }
GossipDatagramHandlingTest >> testADatagramFillingTheBufferIsNotParsedAtAll [
	"It is a prefix of a message, and a prefix either fails to parse or - worse -
	parses into something shorter that says what was never sent."

	| mark |
	mark := gossiper loggedLines size.
	server received: (String new: server bufferSize) from: from.
	self assert: gossiper receivedMessages isEmpty.
	self assert:
		((gossiper loggedLines allButFirst: mark) anySatisfy: [ :each |
			 each includesSubstring: 'cut short' ])
]

{ #category : 'tests' }
GossipDatagramHandlingTest >> testAReadableDatagramStillArrives [
	"The guard must not cost the ordinary case."

	server
		received: (gossiper encode: (gossiper protocol synMessageFrom: nil))
		from: from.
	self assert: gossiper receivedMessages size equals: 1
]

{ #category : 'tests' }
GossipDatagramHandlingTest >> testAnUnreadableDatagramDoesNotStopTheLoop [
	"The whole point. Before this, one of these closed the socket and discovery was
	over for this image until somebody noticed."

	self
		shouldnt: [ server received: 'this is not a message at all' from: from ]
		raise: Error.
	self
		shouldnt: [ server received: '[2,''default'',' from: from ]
		raise: Error
]
