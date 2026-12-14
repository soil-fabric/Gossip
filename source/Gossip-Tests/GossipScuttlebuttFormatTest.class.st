"
The plain-data format of the scuttlebutt protocol: the head, the three kinds, what is carried and what is thrown away. The datagrams are those two gossipers send each other in one round over a GossipLoopbackNetwork, read back as plain data.
"
Class {
	#name : 'GossipScuttlebuttFormatTest',
	#superclass : 'TestCase',
	#instVars : [
		'network',
		'a',
		'b',
		'reader',
		'sender'
	],
	#category : 'Gossip-Tests',
	#package : 'Gossip-Tests'
}

{ #category : 'private' }
GossipScuttlebuttFormatTest >> ack [

	^ STON fromString: (network datagramsOfKind: #ack) first third
]

{ #category : 'private' }
GossipScuttlebuttFormatTest >> ack2 [

	^ STON fromString: (network datagramsOfKind: #ack2) first third
]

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
	^ other encode: (other protocol synMessageFrom: other localEndpoint)
]

{ #category : 'private' }
GossipScuttlebuttFormatTest >> droppedLines [

	^ reader loggedLines select: [ :each | each includesSubstring: 'dropped a datagram' ]
]

{ #category : 'running' }
GossipScuttlebuttFormatTest >> setUp [

	super setUp.
	network := GossipLoopbackNetwork clusterOf: 2 protocol: #scuttlebutt.
	a := network gossipers detect: [ :each | each localEndpoint port = 4001 ].
	b := network gossipers detect: [ :each | each localEndpoint port = 4002 ].
	a stateAt: 'flags' put: { true. false. nil. 'x'. 7 }.
	a stateAt: 'meta' put: (Dictionary new
			 at: 'k' put: 1;
			 at: 'list' put: #( 1 2 );
			 yourself).
	a gossip.
	network deliverAll.
	reader := GossipMessageKeepingGossiper new
		          address: #[ 10 0 0 3 ];
		          port: 4003;
		          protocolName: #scuttlebutt;
		          cluster: 'alpha';
		          yourself.
	sender := GossipEndpoint address: #[ 10 0 0 1 ] port: 4001
]

{ #category : 'private' }
GossipScuttlebuttFormatTest >> syn [

	^ STON fromString: (network datagramsOfKind: #syn) first third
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
	reader received: 'GossipSynMessage { }' from: other.
	reader received: 'GossipSynMessage { }' from: other.
	self assert: self droppedLines size equals: 2.
	self assert: (reader trafficSnapshot at: 'dropped.foreign') equals: 5.
	self assert: (self droppedLines first includesSubstring: sender printString).
	self assert: (self droppedLines last includesSubstring: other printString)
]

{ #category : 'tests' }
GossipScuttlebuttFormatTest >> testAListValueIsNotSupported [

	self should: [ a addToList: 'list' item: 1 ] raise: Error.
	self should: [ a removeFromList: 'list' item: 1 ] raise: Error
]

{ #category : 'tests' }
GossipScuttlebuttFormatTest >> testAMalformedDatagramIsUnreadableAndNotForeign [
	"Through the server, which is where unreadable datagrams are counted."

	reader server received: '[2,''alpha'',' from: sender.
	reader server received: '[2,''alpha'',''bogus'',nil,[]]' from: sender.
	reader server received: '[2,''alpha'',''syn'',nil]' from: sender.
	reader server received: '[2,''alpha'',''syn'',nil,[]]' from: sender.
	self assert: reader readMessages isEmpty.
	self assert: (reader trafficSnapshot at: 'dropped.unreadable') equals: 4.
	self assert: (reader trafficSnapshot at: 'dropped.foreign') equals: 0
]

{ #category : 'tests' }
GossipScuttlebuttFormatTest >> testASynCarriesTheDigestsOfWhatIsHeld [

	| digest |
	self assert: self syn size equals: 6.
	self assert: self syn sixth equals: 1.
	self assert: self syn fifth size equals: 1.
	digest := self syn fifth first.
	self assert: digest size equals: 5.
	self assert: digest first equals: '10.0.0.1:4001'.
	self assert: (digest at: 2) equals: a generation.
	self assert: (digest at: 3) equals: 1.
	self assert: (digest at: 4) equals: 5.
	self assert: (digest at: 5) equals: 0
]

{ #category : 'tests' }
GossipScuttlebuttFormatTest >> testAValueThatIsNotPlainDataIsRefusedWhenItIsWritten [

	#( 'object' 'date' 'float' 'set' ) with: {
			GossipEndpoint example1.
			Date today.
			1.5.
			Set new } do: [ :key :value |
		self should: [ a stateAt: key put: value ] raise: Error.
		self
			assert: (a valueOfKey: key atMember: a localEndpoint ifAbsent: [ #none ])
			equals: #none ].
	self
		should: [ a stateAt: 'nested' put: { 1. { GossipEndpoint example1 } } ]
		raise: Error
]

{ #category : 'tests' }
GossipScuttlebuttFormatTest >> testAnAck2CarriesWhatTheOtherSideAskedFor [

	| delta |
	self assert: self ack2 size equals: 5.
	delta := self ack2 fifth first.
	self assert: delta size equals: 7.
	self assert: delta first equals: '10.0.0.1:4001'.
	self assert: (delta at: 4) equals: 0.
	self assert: (delta at: 5) equals: 5.
	self assert: (delta at: 7) size equals: 5.
	self assert: (delta at: 7) first equals: { 'service.base'. 1. '10.0.0.1:80' }
]

{ #category : 'tests' }
GossipScuttlebuttFormatTest >> testAnAckCarriesADigestOfWhatItLacksAndADeltaOfWhatTheAskerLacks [

	| delta |
	self assert: self ack size equals: 6.
	self assert: self ack fifth size equals: 1.
	self assert: self ack fifth first first equals: '10.0.0.1:4001'.
	self assert: self ack fifth first fourth equals: 0.
	self assert: self ack sixth size equals: 1.
	delta := self ack sixth first.
	self assert: delta first equals: '10.0.0.2:4002'.
	self
		assert: (delta at: 7) first
		equals: { 'service.base'. 1. '10.0.0.2:80' }
]

{ #category : 'tests' }
GossipScuttlebuttFormatTest >> testAnEndpointIsAStringOfAddressAndPort [

	self assert: self syn fourth equals: '10.0.0.1:4001'.
	self assert: self syn fifth first first equals: '10.0.0.1:4001'
]

{ #category : 'tests' }
GossipScuttlebuttFormatTest >> testAnEndpointIsReadAsTheKindOfAddressTheGossiperHas [
	"A SocketAddress is what an image has for itself in a deployment, and its hash is not that of a ByteArray with the same bytes: an endpoint read as the wrong kind is not found where it is kept."

	| socketReader read |
	socketReader := GossipMessageKeepingGossiper new
		                address: (SocketAddress fromDottedString: '10.0.0.3');
		                port: 4003;
		                protocolName: #scuttlebutt;
		                cluster: 'alpha';
		                yourself.
	read := socketReader protocol endpointFrom: '10.0.0.1:4001'.
	self assert: read address class equals: SocketAddress.
	self
		assert: read hash
		equals: (GossipEndpoint
				 address: (SocketAddress fromDottedString: '10.0.0.1')
				 port: 4001) hash.
	self
		assert: (a protocol endpointFrom: '10.0.0.1:4001') address class
		equals: ByteArray
]

{ #category : 'tests' }
GossipScuttlebuttFormatTest >> testAnObserversSynHasNoSender [

	| syn |
	syn := STON fromString: (a encode: (a protocol synMessageFrom: nil)).
	self assert: syn fourth isNil.
	reader received: (STON toString: syn) from: sender.
	self assert: reader readMessages first value fourth isNil
]

{ #category : 'tests' }
GossipScuttlebuttFormatTest >> testEveryKindIsWrittenTheSameWayAfterItWasRead [

	(network datagrams collect: #third) do: [ :each |
		self assert: (a encode: (STON fromString: each)) equals: each ]
]

{ #category : 'tests' }
GossipScuttlebuttFormatTest >> testPlainValuesOfEveryKindSurvive [

	| entries |
	entries := self ack2 fifth first last.
	self
		assert: (entries detect: [ :each | each first = 'flags' ]) last
		equals: { true. false. nil. 'x'. 7 }.
	self
		assert: (entries detect: [ :each | each first = 'meta' ]) last
		equals: (Dictionary new
				 at: 'k' put: 1;
				 at: 'list' put: #( 1 2 );
				 yourself)
]

{ #category : 'tests' }
GossipScuttlebuttFormatTest >> testTheHeadIsFormatVersionClusterKindAndSender [

	self
		assert: ({ self syn. self ack. self ack2 } collect: [ :each | each first: 4 ])
		equals: {
				{ 2. 'alpha'. 'syn'. '10.0.0.1:4001' }.
				{ 2. 'alpha'. 'ack'. '10.0.0.2:4002' }.
				{ 2. 'alpha'. 'ack2'. '10.0.0.1:4001' } }
]

{ #category : 'tests' }
GossipScuttlebuttFormatTest >> testTheOldFormatIsThrownAwayWithoutBeingRead [
	"Not parsed at all: a datagram that names a class is not turned into an object of it."

	reader received: (STON toString: GossipSynMessage new) from: sender.
	reader received: 'NoSuchGossipMessage { #sender : nil }' from: sender.
	self assert: reader readMessages isEmpty.
	self assert: (reader trafficSnapshot at: 'dropped.foreign') equals: 2.
	self assert: (reader trafficSnapshot at: 'dropped.unreadable') equals: 0.
	self assert: self droppedLines size equals: 1
]

{ #category : 'tests' }
GossipScuttlebuttFormatTest >> testTheWireCarriesNoClassNames [

	(network datagrams collect: #third) do: [ :each |
		self deny: (each includesSubstring: 'Gossip') ]
]
