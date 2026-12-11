"
The plain-data format of the scuttlebutt protocol: the head, the three kinds, what is carried and what is thrown away.
"

Class {
	#name : 'GossipScuttlebuttFormatTest',
	#superclass : 'TestCase',
	#instVars : [
		'exchange',
		'reader',
		'sender'
	],
	#category : 'Gossip-Tests',
	#package : 'Gossip-Tests'
}

{ #category : 'private' }
GossipScuttlebuttFormatTest >> datagramOfCluster: aCluster [
	"A syn of a gossiper of the given cluster, as it would arrive."

	| other |
	other := Gossiper new
		         address: #[ 10 0 0 9 ];
		         port: 4009;
		         protocolName: #scuttlebutt;
		         cluster: aCluster;
		         yourself.
	^ other encode: (other protocol
			   newSynMessageFrom: other localEndpoint
			   digests: OrderedCollection new)
]

{ #category : 'private' }
GossipScuttlebuttFormatTest >> droppedLines [

	^ reader loggedLines select: [ :each | each includesSubstring: 'dropped a datagram' ]
]

{ #category : 'private' }
GossipScuttlebuttFormatTest >> readBack: aMessage by: aGossiper [
	"What the reader makes of the datagram a gossiper wrote for a message."

	reader readMessages removeAll.
	reader received: (aGossiper encode: aMessage) from: sender.
	^ reader readMessages first value
]

{ #category : 'running' }
GossipScuttlebuttFormatTest >> setUp [

	super setUp.
	exchange := GossipExampleExchange new.
	exchange gossipers do: [ :each |
		each
			protocolName: #scuttlebutt;
			cluster: 'alpha' ].
	reader := GossipMessageKeepingGossiper new
		          address: #[ 10 0 0 3 ];
		          port: 4003;
		          protocolName: #scuttlebutt;
		          cluster: 'alpha';
		          yourself.
	sender := GossipEndpoint address: #[ 10 0 0 1 ] port: 4001
]

{ #category : 'tests' }
GossipScuttlebuttFormatTest >> testADatagramOfAnUnknownFormatVersionIsThrownAway [

	reader received: '[3,''alpha'',''syn'',nil,[]]' from: sender.
	self assert: reader readMessages isEmpty.
	self assert: (reader trafficSnapshot at: 'dropped.foreign') equals: 1.
	self assert: (self droppedLines first includesSubstring: 'format version 3')
]

{ #category : 'tests' }
GossipScuttlebuttFormatTest >> testADatagramOfAnotherClusterIsThrownAway [

	reader received: (self datagramOfCluster: 'beta') from: sender.
	self assert: reader readMessages isEmpty.
	self assert: (reader trafficSnapshot at: 'dropped.foreign') equals: 1.
	self assert: (reader trafficSnapshot at: 'dropped.unreadable') equals: 0.
	self assert: self droppedLines size equals: 1.
	self assert: (self droppedLines first includesSubstring: 'beta')
]

{ #category : 'tests' }
GossipScuttlebuttFormatTest >> testADropIsSaidOncePerSenderAndCountedEveryTime [

	| other |
	other := GossipEndpoint address: #[ 10 0 0 8 ] port: 4008.
	3 timesRepeat: [
		reader received: (self datagramOfCluster: 'beta') from: sender ].
	reader received: (STON toString: exchange syn) from: other.
	reader received: (STON toString: exchange syn) from: other.
	self assert: self droppedLines size equals: 2.
	self assert: (reader trafficSnapshot at: 'dropped.foreign') equals: 5.
	self assert: (self droppedLines first includesSubstring: sender printString).
	self assert: (self droppedLines last includesSubstring: other printString)
]

{ #category : 'tests' }
GossipScuttlebuttFormatTest >> testAListValueIsNotSupported [

	self should: [ exchange a addToList: 'list' item: 1 ] raise: Error.
	self should: [ exchange a removeFromList: 'list' item: 1 ] raise: Error
]

{ #category : 'tests' }
GossipScuttlebuttFormatTest >> testAMalformedDatagramIsUnreadableAndNotForeign [
	"Through the server, which is where unreadable datagrams are counted."

	reader server received: '[2,''alpha'',' from: sender.
	reader server received: '[2,''alpha'',''bogus'',nil,[]]' from: sender.
	self assert: reader readMessages isEmpty.
	self assert: (reader trafficSnapshot at: 'dropped.unreadable') equals: 2.
	self assert: (reader trafficSnapshot at: 'dropped.foreign') equals: 0
]

{ #category : 'tests' }
GossipScuttlebuttFormatTest >> testASynIsReadBackWithItsDigests [

	| read |
	read := self readBack: exchange syn by: exchange a.
	self assert: read class equals: GossipSynMessage.
	self assert: read digests size equals: 1.
	self assert: read digests first endpoint equals: exchange a localEndpoint.
	self
		assert: read digests first generation
		equals: exchange a localEndpointState generation.
	self
		assert: read digests first version
		equals: exchange a localEndpointState maxVersion.
	self assert: read sender equals: exchange a localEndpoint
]

{ #category : 'tests' }
GossipScuttlebuttFormatTest >> testAValueThatIsNotPlainDataIsRefusedWhenItIsWritten [

	| gossiper |
	gossiper := exchange a.
	#( 'object' 'date' 'float' 'set' ) with: {
			GossipEndpoint example1.
			Date today.
			1.5.
			Set new } do: [ :key :value |
		self should: [ gossiper stateAt: key put: value ] raise: Error.
		self deny: (gossiper localEndpointState allStates applicationStates includesKey: key) ].
	self
		should: [ gossiper stateAt: 'nested' put: { 1. { GossipEndpoint example1 } } ]
		raise: Error
]

{ #category : 'tests' }
GossipScuttlebuttFormatTest >> testAnAck2IsReadBackWithWhatItCarries [

	| read delta |
	read := self readBack: exchange ack2 by: exchange a.
	self assert: read class equals: GossipAck2Message.
	delta := read delta at: exchange a localEndpoint.
	self assert: (delta applicationStateAt: 'busy') value equals: 3.
	self
		assert: (delta applicationStateAt: 'busy') version
		equals:
		(exchange a localEndpointState applicationStateAt: 'busy') version
]

{ #category : 'tests' }
GossipScuttlebuttFormatTest >> testAnAckIsReadBackWithWhatItCarries [

	| read delta |
	read := self readBack: exchange ack by: exchange b.
	self assert: read class equals: GossipAckMessage.
	self assert: read digests size equals: exchange ack digests size.
	self assert: read digests first endpoint equals: exchange a localEndpoint.
	self assert: read digests first version equals: 0.
	delta := read delta at: exchange b localEndpoint.
	self
		assert: (delta applicationStateAt: 'service.meta') value
		equals: '10.0.0.2:80'.
	self
		assert: delta generation
		equals: exchange b localEndpointState generation.
	self
		assert: delta heartbeatState version
		equals: exchange b localEndpointState heartbeatState version
]

{ #category : 'tests' }
GossipScuttlebuttFormatTest >> testAnEndpointIsReadAsTheKindOfAddressTheGossiperHas [
	"A SocketAddress is what an image has for itself in a deployment, and its hash is not that of a ByteArray with the same bytes: an endpoint read as the wrong kind is not found in the table it belongs to."

	| socketReader read |
	socketReader := GossipMessageKeepingGossiper new
		                address: (SocketAddress fromDottedString: '10.0.0.3');
		                port: 4003;
		                protocolName: #scuttlebutt;
		                cluster: 'alpha';
		                yourself.
	socketReader
		received: (exchange a encode: exchange syn)
		from: sender.
	read := socketReader readMessages first value.
	self assert: read digests first endpoint address class equals: SocketAddress.
	self
		assert: read digests first endpoint hash
		equals: (GossipEndpoint
				 address: (SocketAddress fromDottedString: '10.0.0.1')
				 port: 4001) hash.
	self
		assert: (self readBack: exchange syn by: exchange a) digests first endpoint address class
		equals: ByteArray
]

{ #category : 'tests' }
GossipScuttlebuttFormatTest >> testAnEndpointIsAStringOfAddressAndPort [

	| array |
	array := STON fromString: (exchange a encode: exchange syn).
	self assert: array fourth equals: '10.0.0.1:4001'.
	self assert: array fifth first first equals: '10.0.0.1:4001'
]

{ #category : 'tests' }
GossipScuttlebuttFormatTest >> testAnObserversSynHasNoSender [

	| syn array read |
	syn := exchange a protocol
		       newSynMessageFrom: nil
		       digests: exchange a endpoints digests.
	array := STON fromString: (exchange a encode: syn).
	self assert: array fourth isNil.
	read := self readBack: syn by: exchange a.
	self assert: read class equals: GossipSynMessage.
	self assert: (read instVarNamed: 'sender') isNil
]

{ #category : 'tests' }
GossipScuttlebuttFormatTest >> testEveryKindIsWrittenTheSameWayAfterItWasRead [

	{ exchange syn -> exchange a. exchange ack -> exchange b. exchange ack2 -> exchange a }
		do: [ :each |
			self
				assert: (exchange a encode: (self readBack: each key by: each value))
				equals: (each value encode: each key) ]
]

{ #category : 'tests' }
GossipScuttlebuttFormatTest >> testPlainValuesOfEveryKindSurvive [

	| delta |
	delta := (self readBack: exchange ack2 by: exchange a) delta at:
		         exchange a localEndpoint.
	self
		assert: (delta applicationStateAt: 'flags') value
		equals: { true. false. nil. 'x'. 7 }.
	self
		assert: (delta applicationStateAt: 'meta') value
		equals: (Dictionary new
				 at: 'k' put: 1;
				 at: 'list' put: #( 1 2 );
				 yourself)
]

{ #category : 'tests' }
GossipScuttlebuttFormatTest >> testTheHeadIsFormatVersionClusterKindAndSender [

	| heads |
	heads := { exchange syn. exchange ack. exchange ack2 } collect: [ :each |
		         (STON fromString: (exchange a encode: each)) first: 4 ].
	self
		assert: heads
		equals: {
				{ 2. 'alpha'. 'syn'. '10.0.0.1:4001' }.
				{ 2. 'alpha'. 'ack'. '10.0.0.2:4002' }.
				{ 2. 'alpha'. 'ack2'. '10.0.0.1:4001' } }
]

{ #category : 'tests' }
GossipScuttlebuttFormatTest >> testTheOldFormatIsThrownAwayWithoutBeingRead [
	"Not parsed at all: a datagram that names a class is not turned into an object of it."

	reader received: (STON toString: exchange syn) from: sender.
	reader received: 'NoSuchGossipMessage { #sender : nil }' from: sender.
	self assert: reader readMessages isEmpty.
	self assert: (reader trafficSnapshot at: 'dropped.foreign') equals: 2.
	self assert: (reader trafficSnapshot at: 'dropped.unreadable') equals: 0.
	self assert: self droppedLines size equals: 1
]

{ #category : 'tests' }
GossipScuttlebuttFormatTest >> testTheWireCarriesNoClassNames [

	{ exchange syn. exchange ack. exchange ack2 } do: [ :each |
		self deny: ((exchange a encode: each) includesSubstring: 'Gossip') ]
]
