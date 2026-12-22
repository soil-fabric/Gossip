"
Two gossipers on real sockets reach the state of each other.
"

Class {
	#name : 'GossipConvergenceTest',
	#superclass : 'TestCase',
	#instVars : [
		'a',
		'b'
	],
	#category : 'Gossip-Tests',
	#package : 'Gossip-Tests'
}

{ #category : 'private' }
GossipConvergenceTest >> newGossiperOnPort: anInteger [
	"Listening, but not looping: a test says when a round happens."

	| gossiper |
	gossiper := TestGossiper new
		            address: #[ 127 0 0 1 ];
		            port: anInteger;
		            cluster: 'alpha';
		            yourself.
	gossiper server run.
	^ gossiper
]

{ #category : 'private' }
GossipConvergenceTest >> roundsUntil: aBlock [

	60 timesRepeat: [
		aBlock value ifTrue: [ ^ self ].
		a gossip.
		b gossip.
		20 milliSeconds wait ].
	self assert: aBlock value
]

{ #category : 'running' }
GossipConvergenceTest >> setUp [

	super setUp.
	a := self newGossiperOnPort: 9151.
	b := self newGossiperOnPort: 9152.
	a seedNodes: { b localEndpoint }.
	b seedNodes: { a localEndpoint }.
	a stateAt: 'service.base' put: '10.0.0.1:80'.
	b stateAt: 'service.meta' put: '10.0.0.2:80'
]

{ #category : 'running' }
GossipConvergenceTest >> tearDown [

	a stop.
	b stop.
	super tearDown
]

{ #category : 'tests' }
GossipConvergenceTest >> testAChangedValueArrives [

	self roundsUntil: [ (self valueOf: 'service.base' at: b from: a) notNil ].
	a stateAt: 'service.base' put: '10.0.0.1:81'.
	self roundsUntil: [
		(self valueOf: 'service.base' at: b from: a) = '10.0.0.1:81' ]
]

{ #category : 'tests' }
GossipConvergenceTest >> testARestartedMemberReplacesWhatWasHeld [

	self roundsUntil: [ (self valueOf: 'service.base' at: b from: a) notNil ].
	a restart.
	a stateAt: 'service.other' put: 'after'.
	self roundsUntil: [
		(self valueOf: 'service.other' at: b from: a) = 'after' ].
	self assert: (self valueOf: 'service.base' at: b from: a) isNil
]

{ #category : 'tests' }
GossipConvergenceTest >> testNothingIsThrownAwayBetweenTwoOfTheSameProtocol [

	self roundsUntil: [ (self valueOf: 'service.base' at: b from: a) notNil ].
	self assert: (a trafficSnapshot at: 'dropped.foreign') equals: 0.
	self assert: (b trafficSnapshot at: 'dropped.foreign') equals: 0.
	self assert: (a trafficSnapshot at: 'dropped.unreadable') equals: 0.
	self assert: (b trafficSnapshot at: 'dropped.unreadable') equals: 0
]

{ #category : 'tests' }
GossipConvergenceTest >> testTwoGossipersReachTheStateOfEachOther [
		self roundsUntil: [
		(self valueOf: 'service.base' at: b from: a) notNil
			and: [ (self valueOf: 'service.meta' at: a from: b) notNil ] ].
	self
		assert: (self valueOf: 'service.base' at: b from: a)
		equals: '10.0.0.1:80'.
	self
		assert: (self valueOf: 'service.meta' at: a from: b)
		equals: '10.0.0.2:80'.
	self assert: a memberEndpoints size equals: 2.
	self assert: b memberEndpoints size equals: 2.
	self assert: (a lastSeenOfMember: b localEndpoint) notNil
]

{ #category : 'private' }
GossipConvergenceTest >> valueOf: aKey at: aGossiper from: anotherGossiper [
	"What aGossiper holds of the key of anotherGossiper, or nil."

	^ aGossiper
		  valueOfKey: aKey
		  atMember: anotherGossiper localEndpoint
		  ifAbsent: [ nil ]
]
