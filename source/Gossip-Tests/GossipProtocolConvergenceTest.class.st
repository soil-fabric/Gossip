"
Two gossipers on real sockets reach the state of each other, whichever protocol they speak. The tests are written once and run for each protocol by a subclass that names it (GossipLegacyConvergenceTest, GossipScuttlebuttConvergenceTest): what one protocol reaches the other has to reach as well.
"

Class {
	#name : 'GossipProtocolConvergenceTest',
	#superclass : 'TestCase',
	#instVars : [
		'a',
		'b'
	],
	#category : 'Gossip-Tests',
	#package : 'Gossip-Tests'
}

{ #category : 'testing' }
GossipProtocolConvergenceTest class >> isAbstract [

	^ self == GossipProtocolConvergenceTest
]

{ #category : 'private' }
GossipProtocolConvergenceTest >> newGossiperOnPort: anInteger [
	"Listening, but not looping: a test says when a round happens."

	| gossiper |
	gossiper := TestGossiper new
		            address: #[ 127 0 0 1 ];
		            port: anInteger;
		            protocolName: self protocolName;
		            cluster: 'alpha';
		            yourself.
	gossiper server run.
	^ gossiper
]

{ #category : 'accessing' }
GossipProtocolConvergenceTest >> protocolName [

	^ self subclassResponsibility
]

{ #category : 'private' }
GossipProtocolConvergenceTest >> roundsUntil: aBlock [

	60 timesRepeat: [
		aBlock value ifTrue: [ ^ self ].
		a gossip.
		b gossip.
		20 milliSeconds wait ].
	self assert: aBlock value
]

{ #category : 'running' }
GossipProtocolConvergenceTest >> setUp [

	super setUp.
	a := self newGossiperOnPort: 9151.
	b := self newGossiperOnPort: 9152.
	a seedNodes: { b localEndpoint }.
	b seedNodes: { a localEndpoint }.
	a stateAt: 'service.base' put: '10.0.0.1:80'.
	b stateAt: 'service.meta' put: '10.0.0.2:80'
]

{ #category : 'running' }
GossipProtocolConvergenceTest >> tearDown [

	a stop.
	b stop.
	super tearDown
]

{ #category : 'tests' }
GossipProtocolConvergenceTest >> testAChangedValueArrives [

	self roundsUntil: [ (self valueOf: 'service.base' at: b from: a) notNil ].
	a stateAt: 'service.base' put: '10.0.0.1:81'.
	self roundsUntil: [
		(self valueOf: 'service.base' at: b from: a) = '10.0.0.1:81' ]
]

{ #category : 'tests' }
GossipProtocolConvergenceTest >> testARestartedMemberReplacesWhatWasHeld [

	| before |
	self roundsUntil: [ (self valueOf: 'service.base' at: b from: a) notNil ].
	before := (b endpoints endpointStateAt: a localEndpoint) generation.
	a restart.
	a stateAt: 'service.other' put: 'after'.
	self roundsUntil: [
		(self valueOf: 'service.other' at: b from: a) = 'after' ].
	self assert: (b endpoints endpointStateAt: a localEndpoint) generation > before.
	self assert: (self valueOf: 'service.base' at: b from: a) isNil
]

{ #category : 'tests' }
GossipProtocolConvergenceTest >> testNothingIsThrownAwayBetweenTwoOfTheSameProtocol [

	self roundsUntil: [ (self valueOf: 'service.base' at: b from: a) notNil ].
	self assert: (a trafficSnapshot at: 'dropped.foreign') equals: 0.
	self assert: (b trafficSnapshot at: 'dropped.foreign') equals: 0.
	self assert: (a trafficSnapshot at: 'dropped.unreadable') equals: 0.
	self assert: (b trafficSnapshot at: 'dropped.unreadable') equals: 0
]

{ #category : 'tests' }
GossipProtocolConvergenceTest >> testTwoGossipersReachTheStateOfEachOther [
	"The same expectation for every protocol: that is what 'the same state' means here."

	self roundsUntil: [
		(self valueOf: 'service.base' at: b from: a) notNil
			and: [ (self valueOf: 'service.meta' at: a from: b) notNil ] ].
	self
		assert: (self valueOf: 'service.base' at: b from: a)
		equals: '10.0.0.1:80'.
	self
		assert: (self valueOf: 'service.meta' at: a from: b)
		equals: '10.0.0.2:80'.
	self assert: a endpoints keys size equals: 2.
	self assert: b endpoints keys size equals: 2.
	self
		assert: (b endpoints endpointStateAt: a localEndpoint) generation
		equals: a localEndpointState generation.
	self
		assert: (a endpoints endpointStateAt: b localEndpoint) generation
		equals: b localEndpointState generation.
	self assert: (a endpoints endpointStateAt: b localEndpoint) lastSeen notNil
]

{ #category : 'private' }
GossipProtocolConvergenceTest >> valueOf: aKey at: aGossiper from: anotherGossiper [
	"What aGossiper holds of the key of anotherGossiper, or nil."

	| state |
	state := aGossiper endpoints
		         endpointStateAt: anotherGossiper localEndpoint
		         ifAbsent: [ ^ nil ].
	^ (state allStates applicationStates at: aKey ifAbsent: [ ^ nil ]) value
]
