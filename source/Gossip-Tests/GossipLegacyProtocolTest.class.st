"
What the legacy protocol puts on the wire is what the gossiper put there before protocols could be chosen: the STON of the message object, and nothing else.
"

Class {
	#name : 'GossipLegacyProtocolTest',
	#superclass : 'TestCase',
	#instVars : [
		'exchange'
	],
	#category : 'Gossip-Tests',
	#package : 'Gossip-Tests'
}

{ #category : 'running' }
GossipLegacyProtocolTest >> setUp [

	super setUp.
	exchange := GossipExampleExchange new
]

{ #category : 'tests' }
GossipLegacyProtocolTest >> testASynIsItsStonAsItAlwaysWas [

	self
		assert: (exchange a encode: exchange syn)
		equals: (STON toString: exchange syn).
	self assert: ((exchange a encode: exchange syn) beginsWith: 'GossipSynMessage')
]

{ #category : 'tests' }
GossipLegacyProtocolTest >> testAWrittenMessageIsReadBack [

	| reader |
	reader := GossipMessageKeepingGossiper new
		          protocolName: #legacy;
		          address: #[ 10 0 0 3 ];
		          port: 4003;
		          yourself.
	reader
		received: (exchange a encode: exchange ack2)
		from: exchange a localEndpoint.
	self assert: reader readMessages size equals: 1.
	self
		assert: reader readMessages first value class
		equals: GossipAck2Message
]

{ #category : 'tests' }
GossipLegacyProtocolTest >> testAnAck2IsItsStonAsItAlwaysWas [

	self
		assert: (exchange a encode: exchange ack2)
		equals: (STON toString: exchange ack2).
	self assert: ((exchange a encode: exchange ack2) beginsWith: 'GossipAck2Message')
]

{ #category : 'tests' }
GossipLegacyProtocolTest >> testAnAckIsItsStonAsItAlwaysWas [

	self
		assert: (exchange b encode: exchange ack)
		equals: (STON toString: exchange ack).
	self assert: ((exchange b encode: exchange ack) beginsWith: 'GossipAckMessage')
]

{ #category : 'tests' }
GossipLegacyProtocolTest >> testAnObserversSynIsItsStonAsItAlwaysWas [

	| syn |
	syn := GossipSynMessage new
		       digests: exchange a endpoints digests;
		       yourself.
	self
		assert: (exchange a encode: syn)
		equals: (STON toString: syn)
]

{ #category : 'tests' }
GossipLegacyProtocolTest >> testItRefusesNothingTheOtherProtocolWould [
	"A cluster not named in what it writes, a value that is not plain data, a list value: all of it is the other protocol's business."

	exchange a cluster: 'elsewhere'.
	exchange a stateAt: 'object' put: GossipEndpoint example1.
	exchange a addToList: 'list' item: 1.
	self assert: (exchange a encode: exchange syn) equals: (STON toString: exchange syn)
]
