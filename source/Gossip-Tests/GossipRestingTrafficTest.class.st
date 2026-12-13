"
What a cluster of the scuttlebutt protocol says when nothing changes: digests, and in the answers nothing. The heartbeats move every round and the keys do not, so no ack and no ack2 carries a digest or a delta, and what a change costs is one delta for the key that moved.
"
Class {
	#name : 'GossipRestingTrafficTest',
	#superclass : 'TestCase',
	#instVars : [
		'network'
	],
	#category : 'Gossip-Tests',
	#package : 'Gossip-Tests'
}

{ #category : 'private' }
GossipRestingTrafficTest >> datagramsOfKind: aSymbol carrying: aPlace [
	"How many datagrams of that kind have something in the part at that place."

	^ (network datagramsOfKind: aSymbol) count: [ :each |
		  (STON fromString: each third) size >= aPlace
			  and: [ ((STON fromString: each third) at: aPlace) notEmpty ] ]
]

{ #category : 'running' }
GossipRestingTrafficTest >> setUp [

	super setUp.
	network := GossipLoopbackNetwork clusterOf: 5 protocol: #scuttlebutt.
	network roundsTimes: 20.
	network forgetDatagrams
]

{ #category : 'tests' }
GossipRestingTrafficTest >> testAChangeCostsOneDeltaAndThenTheClusterIsAtRestAgain [

	| carried |
	network gossipers first stateAt: 'busy' put: 7.
	network roundsTimes: 20.
	carried := (network datagramsOfKind: #ack2) count: [ :each |
		           (STON fromString: each third) fifth notEmpty ].
	self assert: carried > 0.
	network gossipers do: [ :each |
		self
			assert: (each
					 valueOfKey: 'busy'
					 atMember: network gossipers first localEndpoint
					 ifAbsent: [ nil ])
			equals: 7 ].
	network forgetDatagrams.
	network roundsTimes: 5.
	self assert: (self datagramsOfKind: #ack carrying: 5) equals: 0.
	self assert: (self datagramsOfKind: #ack carrying: 6) equals: 0.
	self assert: (self datagramsOfKind: #ack2 carrying: 5) equals: 0
]

{ #category : 'tests' }
GossipRestingTrafficTest >> testAnAckAndAnAck2AtRestCarryNothing [

	network roundsTimes: 10.
	self assert: (network datagramsOfKind: #ack) notEmpty.
	self assert: (network datagramsOfKind: #ack2) notEmpty.
	(network datagramsOfKind: #ack) do: [ :each |
		self assertEmpty: (STON fromString: each third) fifth.
		self assertEmpty: (STON fromString: each third) sixth ].
	(network datagramsOfKind: #ack2) do: [ :each |
		self assertEmpty: (STON fromString: each third) fifth ]
]
