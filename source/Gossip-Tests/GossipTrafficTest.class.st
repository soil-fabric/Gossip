Class {
	#name : 'GossipTrafficTest',
	#superclass : 'TestCase',
	#instVars : [
		'gossipers'
	],
	#category : 'Gossip-Tests',
	#package : 'Gossip-Tests'
}

{ #category : 'private' }
GossipTrafficTest >> newGossiperOnPort: anInteger [
	"Listening, but not gossiping: a test says when a round happens."

	| gossiper |
	gossiper := TestGossiper new
		            protocolName: #legacy;
		            address: #[ 127 0 0 1 ];
		            port: anInteger;
		            yourself.
	gossiper server run.
	gossipers add: gossiper.
	^ gossiper
]

{ #category : 'running' }
GossipTrafficTest >> setUp [
	super setUp.
	gossipers := OrderedCollection new
]

{ #category : 'running' }
GossipTrafficTest >> tearDown [

	gossipers do: #stop.
	super tearDown
]

{ #category : 'tests' }
GossipTrafficTest >> testADatagramOverTheThresholdIsCountedAsOversize [
	| a b |
	a := self newGossiperOnPort: 9111.
	b := self newGossiperOnPort: 9112.
	a oversizeThreshold: 1.
	a seedNodes: { b localEndpoint }.
	a gossip.
	self waitUntil: [ (a trafficSnapshot at: 'sent.ack2.datagrams') = 1 ].
	self assert: (a trafficSnapshot at: 'sent.syn.oversize') equals: 1.
	self assert: (a trafficSnapshot at: 'sent.ack2.oversize') equals: 1.
	self assert: (b trafficSnapshot at: 'sent.ack.oversize') equals: 0.
	self assert: (b trafficSnapshot at: 'sent.ack.largest') > 0
]

{ #category : 'tests' }
GossipTrafficTest >> testADatagramThatFillsTheBufferIsCountedAsDropped [
	| a server snapshot |
	a := self newGossiperOnPort: 9111.
	server := a server.
	server
		received: (String new: server bufferSize withAll: $a)
		from: GossipEndpoint example2.
	snapshot := a trafficSnapshot.
	self assert: (snapshot at: 'dropped.bufferFilled') equals: 1.
	self assert: (snapshot at: 'dropped.unreadable') equals: 0.
	self assert: (snapshot at: 'received.datagrams') equals: 1.
	self assert: (snapshot at: 'received.bytes') equals: server bufferSize
]

{ #category : 'tests' }
GossipTrafficTest >> testASnapshotIsPlainData [
	| snapshot |
	snapshot := (self newGossiperOnPort: 9111) trafficSnapshot.
	self assert: (snapshot keys allSatisfy: [ :each | each isString ]).
	self assert: (snapshot values allSatisfy: [ :each | each isInteger ]).
	self assert: (snapshot includesKey: 'sent.syn.datagrams').
	self assert: (snapshot includesKey: 'sent.ack2.largest').
	self assert: (snapshot includesKey: 'received.bytes')
]

{ #category : 'tests' }
GossipTrafficTest >> testAnExchangeCountsEachKind [
	| a b sa sb |
	a := self newGossiperOnPort: 9111.
	b := self newGossiperOnPort: 9112.
	a seedNodes: { b localEndpoint }.
	a gossip.
	self waitUntil: [
		(b trafficSnapshot at: 'received.datagrams') = 2 ].
	sa := a trafficSnapshot.
	sb := b trafficSnapshot.
	self assert: (sa at: 'sent.syn.datagrams') equals: 1.
	self assert: (sa at: 'sent.ack.datagrams') equals: 0.
	self assert: (sa at: 'sent.ack2.datagrams') equals: 1.
	self assert: (sb at: 'sent.syn.datagrams') equals: 0.
	self assert: (sb at: 'sent.ack.datagrams') equals: 1.
	self assert: (sb at: 'sent.ack2.datagrams') equals: 0.
	self assert: (sa at: 'sent.syn.bytes') > 0.
	self
		assert: (sa at: 'sent.syn.largest')
		equals: (sa at: 'sent.syn.bytes').
	self
		assert: (sb at: 'received.bytes')
		equals: (sa at: 'sent.syn.bytes') + (sa at: 'sent.ack2.bytes').
	self
		assert: (sa at: 'received.bytes')
		equals: (sb at: 'sent.ack.bytes').
	self assert: (sa at: 'sent.syn.oversize') equals: 0.
	self assert: (sa at: 'dropped.unreadable') equals: 0
]

{ #category : 'tests' }
GossipTrafficTest >> testAnUnreadableDatagramIsCountedAsDropped [
	| a snapshot |
	a := self newGossiperOnPort: 9111.
	a server received: '{ #unterminated : ' from: GossipEndpoint example2.
	snapshot := a trafficSnapshot.
	self assert: (snapshot at: 'dropped.unreadable') equals: 1.
	self assert: (snapshot at: 'dropped.bufferFilled') equals: 0.
	self assert: (snapshot at: 'received.datagrams') equals: 1
]

{ #category : 'tests' }
GossipTrafficTest >> testTheThresholdIsTheOverlayMtuUntilSet [
	| a |
	a := self newGossiperOnPort: 9111.
	self assert: a oversizeThreshold equals: 1280.
	a oversizeThreshold: 1200.
	self assert: a oversizeThreshold equals: 1200.
	self assert: (a trafficSnapshot at: 'oversizeThreshold') equals: 1200
]

{ #category : 'private' }
GossipTrafficTest >> waitUntil: aBlock [

	50 timesRepeat: [
		aBlock value ifTrue: [ ^ self ].
		20 milliSeconds wait ].
	self assert: aBlock value
]
