"
One syn, the ack to it and the ack2 to that, between two gossipers that each hold some plain values. The gossipers are not started and have no socket: the messages are made by the same calls a datagram would set off, and a test puts them on the wire in the format it is about.
"

Class {
	#name : 'GossipExampleExchange',
	#superclass : 'Object',
	#instVars : [
		'a',
		'b',
		'syn',
		'ack',
		'ack2'
	],
	#category : 'Gossip-Tests',
	#package : 'Gossip-Tests'
}

{ #category : 'accessing' }
GossipExampleExchange >> a [
	"The gossiper that asks."

	^ a
]

{ #category : 'accessing' }
GossipExampleExchange >> ack [
	"What b answers a: its digests of what it lacks and everything b holds that a did not mention."

	^ ack
]

{ #category : 'accessing' }
GossipExampleExchange >> ack2 [
	"What a sends back: what b asked for."

	^ ack2
]

{ #category : 'accessing' }
GossipExampleExchange >> b [
	"The gossiper that answers."

	^ b
]

{ #category : 'accessing' }
GossipExampleExchange >> gossipers [

	^ { a. b }
]

{ #category : 'initialization' }
GossipExampleExchange >> initialize [

	super initialize.
	a := Gossiper new
		     protocolName: #legacy;
		     address: #[ 10 0 0 1 ];
		     port: 4001;
		     yourself.
	b := Gossiper new
		     protocolName: #legacy;
		     address: #[ 10 0 0 2 ];
		     port: 4002;
		     yourself.
	a stateAt: 'service.base' put: '10.0.0.1:80'.
	a stateAt: 'busy' put: 3.
	a stateAt: 'flags' put: { true. false. nil. 'x'. 7 }.
	a stateAt: 'meta' put: (Dictionary new
			 at: 'k' put: 1;
			 at: 'list' put: #( 1 2 );
			 yourself).
	b stateAt: 'service.meta' put: '10.0.0.2:80'.
	syn := a protocol
		       newSynMessageFrom: a localEndpoint
		       digests: a endpoints digests.
	ack := b newMessage: GossipAckMessage.
	b endpoints processSynMessage: syn for: ack.
	ack2 := a newMessage: GossipAck2Message.
	a endpoints processAckMessage: ack for: ack2
]

{ #category : 'accessing' }
GossipExampleExchange >> syn [
	"What a opens with."

	^ syn
]
