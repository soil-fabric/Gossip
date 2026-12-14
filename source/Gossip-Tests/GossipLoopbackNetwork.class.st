"
A network of gossipers in one image with nothing between them but a queue: what one sends is put in it as the datagram it is, a string, and is handed to the receiver when the test says so. No sockets, no processes, no clock - the order is the order of sending, and a test that wants a round to end calls #deliverAll.

Every datagram is kept, with its kind and size, so that what a cluster says at rest can be read off afterwards. The kind is taken from the text of the datagram, whichever protocol wrote it, so that the same measurement serves both.
"
Class {
	#name : 'GossipLoopbackNetwork',
	#superclass : 'Object',
	#instVars : [
		'gossipers',
		'pending',
		'datagrams',
		'cutOff',
		'aliases'
	],
	#category : 'Gossip-Tests',
	#package : 'Gossip-Tests'
}

{ #category : 'instance creation' }
GossipLoopbackNetwork class >> clusterOf: aCount protocol: aName [
	"A network with that many gossipers, each of which knows every other as a seed and holds a few keys of its own. Nothing has been sent yet."

	| network |
	network := self new.
	1 to: aCount do: [ :index | network addGossiperNumber: index protocol: aName ].
	network gossipers do: [ :each |
		each seedNodes: (network gossipers collect: #localEndpoint) ].
	^ network
]

{ #category : 'adding' }
GossipLoopbackNetwork >> addAlias: anEndpoint for: aGossiper [
	"A second address under which that gossiper is reached, as a host with two names or a port mapping would have it. It is looked up by the bytes and the port of the endpoint, whatever kind of address it holds, as a datagram is addressed."

	aliases at: anEndpoint printString put: aGossiper
]

{ #category : 'adding' }
GossipLoopbackNetwork >> addGossiperNumber: anIndex protocol: aName [

	^ self
		  addGossiperNumber: anIndex
		  protocol: aName
		  address: { 10. 0. 0. anIndex } asByteArray
		  port: 4000 + anIndex
]

{ #category : 'adding' }
GossipLoopbackNetwork >> addGossiperNumber: anIndex protocol: aName address: anAddress port: aPort [

	| gossiper |
	gossiper := GossipLoopbackGossiper new
		            network: self;
		            address: anAddress;
		            port: aPort;
		            protocolName: aName;
		            cluster: 'alpha';
		            yourself.
	gossiper stateAt: 'service.base' put: '10.0.0.' , anIndex printString , ':80'.
	gossiper stateAt: 'service.meta' put: '10.0.0.' , anIndex printString , ':81'.
	gossiper stateAt: 'busy' put: 0.
	gossipers at: gossiper localEndpoint put: gossiper.
	^ gossiper
]

{ #category : 'adding' }
GossipLoopbackNetwork >> addObserverNumber: anIndex protocol: aName seeds: aCollection [
	"An observer on the network: it takes its rounds with the others and is answered where its syn came from, but it is in no table and not a member."

	| observer |
	observer := GossipLoopbackObserver new
		            network: self;
		            address: { 10. 0. 1. anIndex } asByteArray;
		            port: 5000 + anIndex;
		            protocolName: aName;
		            cluster: 'alpha';
		            seedNodes: aCollection;
		            yourself.
	gossipers at: observer localEndpoint put: observer.
	^ observer
]

{ #category : 'running' }
GossipLoopbackNetwork >> cutOff: aGossiper [
	"What it sends and what is sent to it is lost until #heal."

	cutOff add: aGossiper localEndpoint
]

{ #category : 'accessing' }
GossipLoopbackNetwork >> datagrams [
	"Everything sent since the last #forgetDatagrams, as arrays of kind, size and text."

	^ datagrams
]

{ #category : 'accessing' }
GossipLoopbackNetwork >> datagramsOfKind: aSymbol [

	^ datagrams select: [ :each | each first = aSymbol ]
]

{ #category : 'running' }
GossipLoopbackNetwork >> deliverAll [
	"Until nothing is pending, which includes what the delivered datagrams answer."

	[ pending isEmpty ] whileFalse: [
		| each |
		each := pending removeFirst.
		(gossipers
			 at: (each at: 2)
			 ifAbsent: [ aliases at: (each at: 2) printString ifAbsent: [ nil ] ])
			ifNotNil: [ :gossiper |
			gossiper received: (each at: 3) from: (each at: 1) ] ]
]

{ #category : 'accessing' }
GossipLoopbackNetwork >> forgetDatagrams [

	datagrams := OrderedCollection new
]

{ #category : 'accessing' }
GossipLoopbackNetwork >> gossipers [

	^ gossipers values
]

{ #category : 'running' }
GossipLoopbackNetwork >> heal [

	cutOff := Set new
]

{ #category : 'initialization' }
GossipLoopbackNetwork >> initialize [

	super initialize.
	gossipers := Dictionary new.
	aliases := Dictionary new.
	pending := OrderedCollection new.
	datagrams := OrderedCollection new.
	cutOff := Set new
]

{ #category : 'accessing' }
GossipLoopbackNetwork >> kindInPlainFormat: aString [
	"The third place of the plain format, read from the head of the text without reading the rest: after the version and the cluster, which is a quoted string that may hold an escaped quote, comes the kind as a quoted string."

	| index start |
	index := (aString indexOf: $,) + 2.
	[ (aString at: index) = $' ] whileFalse: [
		(aString at: index) = $\ ifTrue: [ index := index + 1 ].
		index := index + 1 ].
	start := index + 3.
	^ (aString copyFrom: start to: (aString indexOf: $' startingAt: start) - 1)
		  asSymbol
]

{ #category : 'accessing' }
GossipLoopbackNetwork >> kindOf: aString [
	"What a datagram is, read from its text: the third place of the plain format, or the class name the other format starts with."

	aString first = $[ ifTrue: [ ^ self kindInPlainFormat: aString ].
	(aString beginsWith: 'GossipSynMessage') ifTrue: [ ^ #syn ].
	(aString beginsWith: 'GossipAckMessage') ifTrue: [ ^ #ack ].
	(aString beginsWith: 'GossipAck2Message') ifTrue: [ ^ #ack2 ].
	^ #other
]

{ #category : 'running' }
GossipLoopbackNetwork >> roundsTimes: aCount [
	"Every gossiper has one round, one after the other, and what it sets off is delivered before the next one starts."

	aCount timesRepeat: [
		self gossipers do: [ :each |
			each gossip.
			self deliverAll ] ]
]

{ #category : 'sending' }
GossipLoopbackNetwork >> send: aString from: aSource to: aTarget [

	(cutOff includes: aSource) | (cutOff includes: aTarget) ifTrue: [ ^ self ].
	datagrams add: { (self kindOf: aString). aString size. aString }.
	pending add: { aSource. aTarget. aString }
]

{ #category : 'measuring' }
GossipLoopbackNetwork >> sizesOfKind: aSymbol [
	"Mean and largest size in bytes of what was sent of that kind, as an array, or nil if none was."

	| sizes |
	sizes := (self datagramsOfKind: aSymbol) collect: #second.
	sizes isEmpty ifTrue: [ ^ nil ].
	^ { (sizes sum / sizes size) rounded. sizes max }
]
