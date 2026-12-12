"
A gossip model on the simulated network, played with each protocol: members that lose datagrams, a member that restarts, an observer that reads the table, and one run in which three members gossip of their own accord while a loss and a restart happen as events of the run. Written once and run for each protocol by a subclass that names it (GossipLegacyDevsTest, GossipScuttlebuttDevsTest), so that the two are held to the same expectations.

The solver cannot be resumed, so every round is issued before the one run, as in the other tests of this package.
"

Class {
	#name : 'GossipProtocolDevsTest',
	#superclass : 'TestCase',
	#instVars : [
		'gossA',
		'gossB',
		'observer',
		'network',
		'router',
		'simulation',
		'endpointA',
		'endpointB'
	],
	#category : 'Gossip-Simulation-Tests',
	#package : 'Gossip-Simulation-Tests'
}

{ #category : 'testing' }
GossipProtocolDevsTest class >> isAbstract [

	^ self == GossipProtocolDevsTest
]

{ #category : 'running' }
GossipProtocolDevsTest >> addHost: aString with: aGossiper [

	| server |
	server := DEVSPluggableServer new
		          name: ('server' , aString) asSymbol;
		          port: 1;
		          yourself.
	network addHost: (DEVSNetworkHost new
			 name: ('host' , aString) asSymbol;
			 address: aString;
			 addServer: server;
			 yourself).
	server onIncomingDo: [ :message :srv |
		aGossiper
			received: message payload
			from: (GossipEndpoint
					 address: #[ 127 0 0 1 ]
					 port: message sourceAddress asInteger).
		nil ].
	^ server
]

{ #category : 'running' }
GossipProtocolDevsTest >> at: aTime do: aBlock [
	"Have something happen once, while the run is going. A trigger repeats, so the
	block guards itself."

	| done |
	done := false.
	network addComponent: (DEVSPluggableTrigger new
			 name: ('once' , aTime printString) asSymbol;
			 period: aTime;
			 onTickDo: [ :time |
				 done ifFalse: [
						 done := true.
						 aBlock value ] ];
			 yourself)
]

{ #category : 'running' }
GossipProtocolDevsTest >> generationOfAAt: aGossiper [

	^ (aGossiper endpoints endpointStateAt: endpointA ifAbsent: [ ^ nil ])
		  generation
]

{ #category : 'running' }
GossipProtocolDevsTest >> gossiper: aGossiper on: aPort [

	aGossiper
		address: #[ 127 0 0 1 ];
		port: aPort;
		protocolName: self protocolName;
		cluster: 'alpha';
		seedNodes: {
				endpointA.
				endpointB };
		devsServer: (self addHost: aPort printString with: aGossiper).
	^ aGossiper
]

{ #category : 'running' }
GossipProtocolDevsTest >> letTheClocksFollowTheSimulationOf: aCollection [
	"Each gossiper reads the time from a clock of its own, and here they all follow
	the model's clock: one tick is one second. Without this the timestamps would
	come from the wall clock, which has nothing to do with what the run is doing."

	| start |
	start := DateAndTime year: 2026 month: 12 day: 12.
	aCollection do: [ :each |
		each clock: (GossipManualClock from: start) ].
	network addComponent: (DEVSPluggableTrigger new
			 name: #clocks;
			 period: 1;
			 onTickDo: [ :time |
				 aCollection do: [ :each | each clock now: start + time seconds ] ];
			 yourself)
]

{ #category : 'accessing' }
GossipProtocolDevsTest >> protocolName [

	^ self subclassResponsibility
]

{ #category : 'running' }
GossipProtocolDevsTest >> runRounds: aNumber from: aTick doing: aBlock [
	"One round per step, with the step number handed to the block so that a test can say when something happens."

	| tick |
	tick := aTick.
	1 to: aNumber do: [ :each |
		aBlock value: each.
		gossA gossip.
		gossB gossip.
		tick := tick + 12.
		simulation runTo: tick ].
	simulation runTo: tick + 200.
	^ tick + 200
]

{ #category : 'running' }
GossipProtocolDevsTest >> setUp [

	super setUp.
	network := DEVSNetwork new
		           name: #net;
		           yourself.
	router := network router: DEVSFaultInjectingNetworkRouter new.
	endpointA := GossipEndpoint address: #[ 127 0 0 1 ] port: 9001.
	endpointB := GossipEndpoint address: #[ 127 0 0 1 ] port: 9002.
	gossA := self gossiper: DevsGossiper new on: 9001.
	gossB := self gossiper: DevsGossiper new on: 9002.
	observer := self gossiper: GossipDevsObserver new on: 9003.
	gossA stateAt: 'service.test' put: 'before'.
	gossB stateAt: 'service.test' put: 'B'.
	simulation := DEVSSimulation new
		              model: network;
		              coordinator: DEVSRootSolver new;
		              yourself
]

{ #category : 'tests' }
GossipProtocolDevsTest >> testAMemberThatRestartsIsSeenAsANewIncarnation [
	"What it published before is replaced, not merged, and the generation is higher."

	| before |
	before := nil.
	self runRounds: 12 from: 0 doing: [ :round |
		round = 4 ifTrue: [
			before := self generationOfAAt: gossB.
			gossA restart.
			gossA stateAt: 'service.other' put: 'after' ] ].
	self assert: before notNil.
	self assert: (self generationOfAAt: gossB) > before.
	self
		assert:
		((gossB endpoints endpointStateAt: endpointA) applicationStateAt:
			 'service.other') value
		equals: 'after'.
	self
		should: [
			(gossB endpoints endpointStateAt: endpointA) applicationStateAt:
				'service.test' ]
		raise: KeyNotFound
]

{ #category : 'tests' }
GossipProtocolDevsTest >> testAnObserverReadsTheTableAndIsInNobodysTable [

	| endpointObserver |
	endpointObserver := GossipEndpoint address: #[ 127 0 0 1 ] port: 9003.
	#( '9001' '9002' ) do: [ :each |
		router setLatencyBetween: '9003' and: each delay: 20 ].
	self runRounds: 6 from: 0 doing: [ :round | observer gossip ].
	self
		assert: observer endpoints keys asSet
		equals: { endpointA. endpointB } asSet.
	self
		assert:
		((observer endpoints endpointStateAt: endpointA) applicationStateAt:
			 'service.test') value
		equals: 'before'.
	self deny: (gossA endpoints includesKey: endpointObserver).
	self deny: (gossB endpoints includesKey: endpointObserver)
]

{ #category : 'tests' }
GossipProtocolDevsTest >> testMembersConvergeDespiteLostDatagrams [

	"Every round is issued before the run: a network that has nothing pending
	after a drop is not woken by a round fed to it from outside."
	router dropNextNMessagesBetween: '9001' and: '9002' count: 4.
	4 timesRepeat: [
		gossA gossip.
		gossB gossip ].
	simulation runTo: 200.
	self assert: (gossA endpoints includesKey: endpointB).
	self assert: (gossB endpoints includesKey: endpointA).
	self
		assert:
		((gossB endpoints endpointStateAt: endpointA) applicationStateAt:
			 'service.test') value
		equals: 'before'.
	self
		assert:
		((gossA endpoints endpointStateAt: endpointB) applicationStateAt:
			 'service.test') value
		equals: 'B'
]

{ #category : 'tests' }
GossipProtocolDevsTest >> testThreeMembersGossipingOfTheirOwnAccordSurviveALossAndARestartInOneRun [
	"The rounds are nobody's call here: each member gossips every so often on its
	own, with periods that differ so that they interleave. The loss and the restart
	are events of the same run. The third member is cut off from both others at 100
	and restarts while it is, at 170, so what it published before is gone from its
	table and it comes back with a new incarnation; the cut is healed at 220.

	What is asked is what a reader would see: that the others stopped hearing from it
	while it was cut off - its 'last seen' stands still, and it is not nil, because it
	had been heard from before - that afterwards everyone knows everyone and what each
	one says, and that what it said before the restart is replaced rather than kept."

	| gossC endpointC seenAt190 seenAt215 |
	gossC := self gossiper: DevsGossiper new on: 9004.
	endpointC := gossC localEndpoint.
	gossC stateAt: 'service.c' put: 'before'.
	self letTheClocksFollowTheSimulationOf: {
			gossA.
			gossB.
			gossC }.
	gossA devsServer every: 20 do: [ :srv | gossA gossip ].
	gossB devsServer every: 25 do: [ :srv | gossB gossip ].
	gossC devsServer every: 30 do: [ :srv | gossC gossip ].
	self at: 100 do: [
		router simulateNetworkPartition: '9004' and: '9001'.
		router simulateNetworkPartition: '9004' and: '9002' ].
	self at: 170 do: [
		gossC restart.
		gossC stateAt: 'service.after' put: 'after' ].
	self at: 190 do: [ seenAt190 := gossA lastSeenOfMember: endpointC ].
	self at: 215 do: [ seenAt215 := gossA lastSeenOfMember: endpointC ].
	self at: 220 do: [
		router healPartition: '9004' and: '9001'.
		router healPartition: '9004' and: '9002' ].
	simulation := DEVSSimulation new
		              model: network;
		              coordinator: DEVSRootSolver new;
		              yourself.
	simulation runTo: 500.
	self assert: seenAt190 notNil.
	self assert: seenAt215 equals: seenAt190.
	self assert: (gossA lastSeenOfMember: endpointC) > seenAt215.
	{ gossA. gossB. gossC } do: [ :each |
		{ endpointA. endpointB. endpointC } do: [ :member |
			self assert: (each knowsMember: member).
			self assert: (each lastSeenOfMember: member) notNil ] ].
	{ gossA. gossB } do: [ :each |
		self
			assert: (each
					 valueOfKey: 'service.after'
					 atMember: endpointC
					 ifAbsent: [ nil ])
			equals: 'after'.
		self
			assert: (each
					 valueOfKey: 'service.c'
					 atMember: endpointC
					 ifAbsent: [ #absent ])
			equals: #absent ].
	self
		assert: (gossC
				 valueOfKey: 'service.test'
				 atMember: endpointA
				 ifAbsent: [ nil ])
		equals: 'before'.
	self
		assert: (gossC
				 valueOfKey: 'service.test'
				 atMember: endpointB
				 ifAbsent: [ nil ])
		equals: 'B'.
	self
		assert: (gossA lastSeenOfMember: (GossipEndpoint address: #[ 127 0 0 1 ] port: 9999))
		equals: nil
]

{ #category : 'tests' }
GossipProtocolDevsTest >> testWithoutARestartTheGenerationStands [
	"The counter-test, so that the one above measures the restart and not the passing of rounds."

	| before |
	before := nil.
	self runRounds: 10 from: 0 doing: [ :round |
		round = 4 ifTrue: [ before := self generationOfAAt: gossB ] ].
	self assert: before notNil.
	self assert: (self generationOfAAt: gossB) equals: before
]
