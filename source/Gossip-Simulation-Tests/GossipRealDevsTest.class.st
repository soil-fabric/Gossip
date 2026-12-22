"
The real Gossiper in a simulated cluster: the same gossiper a deployment runs, started with #start inside a component of a DEVSProcessSimulation, with its own receiving process, its own loop and a UDP socket that is the simulated one. Nothing of it is replaced - DevsGossiper, which the older tests use, swaps out the sending and has the rounds driven by hand; here the rounds are the gossiper's own, once a second of model time, and what it reads and writes is read and written through the socket calls it makes in production.

The scenarios are those of GossipClusterDevsTest and more: members that lose datagrams, a member that restarts as a new incarnation, one that does not and keeps its generation, an observer that reads the table and is in none, a loss and a restart in one run, and members that can reach each other only through a third.

A member is a component with the address 10.0.0.n whose gossiper listens on port 9001, as the containers of a deployment all do. What the test reads it reads with the readers of the gossiper - memberEndpoints, knowsMember:, lastSeenOfMember:, valueOfKey:atMember:ifAbsent: - and not from its tables. Whatever a test wants to see at a moment of the run it has the simulation do at that moment, with #at:do:.
"
Class {
	#name : 'GossipRealDevsTest',
	#superclass : 'TestCase',
	#instVars : [
		'simulation',
		'gossipers',
		'samples'
	],
	#category : 'Gossip-Simulation-Tests',
	#package : 'Gossip-Simulation-Tests'
}

{ #category : 'running' }
GossipRealDevsTest >> addFirstMemberDeletingItsKeyAt: milliseconds [
	"The first member, publishing a key it deletes at that model time. The deletion is made by a process of the component, after a Delay, as an application would make it: only there is the clock the one of the model, and a tombstone is stamped with it."

	^ (simulation
		   addComponentNamed: (self nameOf: 1)
		   address: (self addressOf: 1)) start: [
		  | gossiper |
		  gossiper := self
			              newGossiper: Gossiper
			              index: 1
			              publishing: {
					              ('service.test' -> 'member 1').
					              ('service.gone' -> 'to go') }.
		  gossiper start.
		  [
		  (Delay forMilliseconds: milliseconds) wait.
		  gossiper removeStateAt: 'service.gone' ] fork ]
]

{ #category : 'running' }
GossipRealDevsTest >> addMember: anIndex [
	"A component, its gossiper started as the first thing it does, with what it publishes about itself."

	^ self addMember: anIndex publishing: { 'service.test' -> ('member ' , anIndex printString) }
]

{ #category : 'running' }
GossipRealDevsTest >> addMember: anIndex publishing: associations [

	^ (simulation
		   addComponentNamed: (self nameOf: anIndex)
		   address: (self addressOf: anIndex)) start: (self blockOf: Gossiper index: anIndex publishing: associations)
]

{ #category : 'running' }
GossipRealDevsTest >> addObserver: anIndex [
	"An observer is a gossiper that never makes itself a member; what a deployment runs on a laptop."

	^ (simulation
		   addComponentNamed: (self nameOf: anIndex)
		   address: (self addressOf: anIndex)) start: (self blockOf: GossipObserver index: anIndex publishing: #(  ))
]

{ #category : 'running' }
GossipRealDevsTest >> addRelayMembers [
	"Three members with a hole in the middle: A and C cannot reach each other at all, B talks to both. A publishes a counter that moves on every two seconds."

	(simulation
		 addComponentNamed: (self nameOf: 1)
		 address: (self addressOf: 1)) start: [
			| gossiper |
			gossiper := self
				            newGossiper: Gossiper
				            index: 1
				            publishing: { 'service.test' -> 'member 1'. 'counter' -> 0 }.
			gossiper start.
			[ | count |
			  count := 0.
			  [ (Delay forSeconds: 2) wait.
			    count := count + 1.
			    gossiper stateAt: 'counter' put: count ] repeat ] fork ].
	self addMember: 2.
	self addMember: 3.
	self router simulateNetworkPartition: (self addressOf: 1) and: (self addressOf: 3)
]

{ #category : 'accessing' }
GossipRealDevsTest >> addressOf: anIndex [

	^ '10.0.0.' , anIndex printString
]

{ #category : 'running' }
GossipRealDevsTest >> blockOf: aGossiperClass index: anIndex publishing: associations [
	"What a component builds when it starts - and again when it restarts: a gossiper of its own, which is the state of the component and goes with it when it crashes."

	^ [ (self newGossiper: aGossiperClass index: anIndex publishing: associations) start ]
]

{ #category : 'accessing' }
GossipRealDevsTest >> bytesOf: anIndex [

	^ ByteArray with: 10 with: 0 with: 0 with: anIndex
]

{ #category : 'accessing' }
GossipRealDevsTest >> endpointOf: anIndex [

	^ GossipEndpoint address: (self bytesOf: anIndex) port: 9001
]

{ #category : 'running' }
GossipRealDevsTest >> gossiperOf: anIndex [

	^ gossipers at: anIndex
]

{ #category : 'running' }
GossipRealDevsTest >> member: anIndex sees: aMemberIndex key: aString [
	"What the gossiper of the first holds of the second under that key, or nil."

	^ (self gossiperOf: anIndex)
		  valueOfKey: aString
		  atMember: (self endpointOf: aMemberIndex)
		  ifAbsent: [ nil ]
]

{ #category : 'accessing' }
GossipRealDevsTest >> nameOf: anIndex [

	^ 'member' , anIndex printString
]

{ #category : 'running' }
GossipRealDevsTest >> newGossiper: aGossiperClass index: anIndex publishing: associations [
	"Made by a process of its component, so that the socket it makes is the simulated one of that component."

	| gossiper |
	gossiper := aGossiperClass new.
	gossiper
		address: (self bytesOf: anIndex);
		port: 9001;
		cluster: 'alpha';
		seedNodes: self seeds;
		tombstoneGracePeriod: 20 seconds.
	associations do: [ :each | gossiper stateAt: each key put: each value ].
	gossipers at: anIndex put: gossiper.
	^ gossiper
]

{ #category : 'running' }
GossipRealDevsTest >> playADeletionWhileAMemberIsCutOffLongerThanTheGrace [
	"Three members, the first publishing a key it deletes at 12 s while the third is cut off from both others, from 8 s to 40 s: longer than the 20 s grace, so that when it is back the others have cleared the tombstone away and the key is one that only the third still holds. Once a second the key is looked for at each member."

	self addFirstMemberDeletingItsKeyAt: 12000.
	self addMember: 2.
	self addMember: 3.
	simulation at: 8000 do: [ :ignored |
		self router
			simulateNetworkPartition: (self addressOf: 3) and: (self addressOf: 1);
			simulateNetworkPartition: (self addressOf: 3) and: (self addressOf: 2) ].
	simulation at: 40000 do: [ :ignored |
		self router
			healPartition: (self addressOf: 3) and: (self addressOf: 1);
			healPartition: (self addressOf: 3) and: (self addressOf: 2) ].
	1000 to: 59000 by: 1000 do: [ :time |
		self sampleAt: time of: [ self whoReadsTheDeletedKey ] ].
	self runTo: 60000
]

{ #category : 'running' }
GossipRealDevsTest >> playALossARestartAndADeletion [
	"The run of #playALossAndARestart with one key of the first member deleted at 12 s, while the third is cut off, and a grace period that is over at about 33 s. Once a second the key is looked for at each member, and the tombstones they hold are counted."

	self addFirstMemberDeletingItsKeyAt: 12000.
	self addMember: 2.
	self addMember: 3.
	simulation at: 10000 do: [ :ignored |
		self router
			simulateNetworkPartition: (self addressOf: 3) and: (self addressOf: 1);
			simulateNetworkPartition: (self addressOf: 3) and: (self addressOf: 2) ].
	simulation at: 17000 crash: (self nameOf: 3).
	simulation
		at: 17500
		restart: (self nameOf: 3)
		with: (self
				 blockOf: Gossiper
				 index: 3
				 publishing: { 'service.after' -> 'after' }).
	simulation at: 22000 do: [ :ignored |
		self router
			healPartition: (self addressOf: 3) and: (self addressOf: 1);
			healPartition: (self addressOf: 3) and: (self addressOf: 2) ].
	1000 to: 59000 by: 1000 do: [ :time |
		self sampleAt: time of: [
			{
				self whoReadsTheDeletedKey.
				self tombstonesHeld } ] ].
	self runTo: 60000
]

{ #category : 'running' }
GossipRealDevsTest >> playALossAndARestart [
	"Three members gossip of their own accord while a cut and a restart happen as events of the run. The third is cut off from both others at 10 s and restarts while it is, at 17.5 s, so what it published before is gone from its table and it comes back as a new incarnation; the cut is healed at 22 s. Once a second the first two look at what each of the three knows of the others, so that a run leaves a trace."

	self addMember: 1.
	self addMember: 2.
	self addMember: 3.
	simulation at: 10000 do: [ :ignored |
		self router
			simulateNetworkPartition: (self addressOf: 3) and: (self addressOf: 1);
			simulateNetworkPartition: (self addressOf: 3) and: (self addressOf: 2) ].
	simulation at: 17000 crash: (self nameOf: 3).
	simulation
		at: 17500
		restart: (self nameOf: 3)
		with: (self
				 blockOf: Gossiper
				 index: 3
				 publishing: { 'service.after' -> 'after' }).
	simulation at: 22000 do: [ :ignored |
		self router
			healPartition: (self addressOf: 3) and: (self addressOf: 1);
			healPartition: (self addressOf: 3) and: (self addressOf: 2) ].
	1000 to: 49000 by: 1000 do: [ :time |
		self sampleAt: time of: [ self whatEachMemberHasSeen ] ].
	self runTo: 50000
]

{ #category : 'running' }
GossipRealDevsTest >> router [

	^ simulation router
]

{ #category : 'running' }
GossipRealDevsTest >> runTo: milliseconds [
	"One run, and a process that died of an error would only show as something missing: so there is none."

	simulation runTo: milliseconds.
	self assert: simulation unhandledErrors isEmpty.
	self assert: simulation leakedProcesses isEmpty
]

{ #category : 'running' }
GossipRealDevsTest >> sampleAt: aTime of: aBlock [
	"Have something looked at while the run goes, in the controller of the run and so outside every component, and keep what the block answers under that time."

	simulation at: aTime do: [ :ignored | samples at: aTime put: aBlock value ]
]

{ #category : 'accessing' }
GossipRealDevsTest >> seeds [
	"All three possible members, as the seeds of a cluster that names them."

	^ (1 to: 3) collect: [ :each | self endpointOf: each ]
]

{ #category : 'running' }
GossipRealDevsTest >> setUp [

	super setUp.
	simulation := DEVSProcessSimulation seed: 17.
	gossipers := Dictionary new.
	samples := Dictionary new
]

{ #category : 'running' }
GossipRealDevsTest >> tearDown [

	DEVSProcessSimulation releaseHooks.
	super tearDown
]

{ #category : 'tests' }
GossipRealDevsTest >> testAKeyDeletedWhileAMemberIsCutOffLongerThanTheGraceComesBackAtNoMember [

	self playADeletionWhileAMemberIsCutOffLongerThanTheGrace.
	self assert: (samples at: 11000) equals: #( 1 2 3 ).
	self assert: (samples at: 39000) equals: #( 3 ).
	40000 to: 59000 by: 1000 do: [ :time |
		self deny: ((samples at: time) includesAny: #( 1 2 )) ].
	self assert: (samples at: 59000) equals: #(  )
]

{ #category : 'tests' }
GossipRealDevsTest >> testALossARestartAndADeletionInOneRunLeaveNoKeyAndNoTombstone [

	self playALossARestartAndADeletion.
	self assert: (samples at: 11000) first equals: #( 1 2 3 ).
	self assert: (samples at: 14000) second > 0.
	self assert: (samples at: 14000) first equals: #( 3 ).
	23000 to: 59000 by: 1000 do: [ :time |
		self assert: (samples at: time) first equals: #(  ) ].
	self assert: (samples at: 59000) second equals: 0.
	1 to: 3 do: [ :one | | snapshot |
		snapshot := (self gossiperOf: one) trafficSnapshot.
		#( 'syn' 'ack' 'ack2' ) do: [ :kind |
			self assert: (snapshot at: 'sent.' , kind , '.oversize') equals: 0 ].
		self assert: (snapshot at: 'dropped.foreign') equals: 0 ].
	1 to: 2 do: [ :one |
		self assert: (self member: one sees: 3 key: 'service.after') equals: 'after' ]
]

{ #category : 'tests' }
GossipRealDevsTest >> testAMemberThatIsStoppedThroughItsGossiperLeavesNothingBehind [
	"Gossiper>>stop is what a process of the component calls when it is told to end: the loop, the receiver and both sockets go, and the others stop hearing from it."

	| seenWhenStopped seenLater |
	self addMember: 1.
	(simulation
		 addComponentNamed: (self nameOf: 2)
		 address: (self addressOf: 2)) start: [
		| gossiper |
		gossiper := self
			            newGossiper: Gossiper
			            index: 2
			            publishing: { 'service.test' -> 'member 2' }.
		[ gossiper start. Semaphore new wait ] ensure: [ gossiper stop ] ].
	simulation at: 10000 stop: (self nameOf: 2).
	self sampleAt: 12000 of: [ (self gossiperOf: 1) lastSeenOfMember: (self endpointOf: 2) ].
	self sampleAt: 20000 of: [ (self gossiperOf: 1) lastSeenOfMember: (self endpointOf: 2) ].
	self runTo: 25000.
	seenWhenStopped := samples at: 12000.
	seenLater := samples at: 20000.
	self assert: seenWhenStopped notNil.
	self assert: seenLater equals: seenWhenStopped.
	self assert: (self member: 1 sees: 2 key: 'service.test') equals: 'member 2'
]

{ #category : 'tests' }
GossipRealDevsTest >> testAMemberThatRestartsIsSeenAsANewIncarnation [
	"What it published before is replaced, not merged, and the generation is higher. It is a power cut: nothing is said goodbye, and what the block of the component builds on its restart is a new gossiper."

	| before |
	self addMember: 1.
	self addMember: 2.
	self sampleAt: 9000 of: [ before := (self gossiperOf: 1) generation ].
	simulation at: 10000 crash: (self nameOf: 1).
	simulation
		at: 11000
		restart: (self nameOf: 1)
		with: (self
				 blockOf: Gossiper
				 index: 1
				 publishing: { 'service.other' -> 'after' }).
	self runTo: 30000.
	self assert: before notNil.
	self assert: (self gossiperOf: 1) generation > before.
	self assert: (self member: 2 sees: 1 key: 'service.other') equals: 'after'.
	self assert: (self member: 2 sees: 1 key: 'service.test') equals: nil
]

{ #category : 'tests' }
GossipRealDevsTest >> testARelayedValueKeepsCounting [
	"What A publishes moves on every two seconds, and what C holds of it moves with it, through B, although A and C never exchange a datagram. The bound is measured, not guessed: what it has to stay clear of is a counter that stands still after the first relay, which falls further behind with every second."

	| mine its |
	self addRelayMembers.
	self sampleAt: 29000 of: [ {
			(self member: 1 sees: 1 key: 'counter').
			(self member: 3 sees: 1 key: 'counter') } ].
	self runTo: 30000.
	mine := (samples at: 29000) first.
	its := (samples at: 29000) second.
	self assert: its notNil.
	self assert: mine - its <= 3
]

{ #category : 'tests' }
GossipRealDevsTest >> testAnObserverReadsTheTableAndIsInNobodysTable [

	self addMember: 1.
	self addMember: 2.
	self addObserver: 3.
	self runTo: 20000.
	self
		assert: (self gossiperOf: 3) memberEndpoints asSet
		equals: { self endpointOf: 1. self endpointOf: 2 } asSet.
	self assert: (self member: 3 sees: 1 key: 'service.test') equals: 'member 1'.
	self assert: (self member: 3 sees: 2 key: 'service.test') equals: 'member 2'.
	self deny: ((self gossiperOf: 1) knowsMember: (self endpointOf: 3)).
	self deny: ((self gossiperOf: 2) knowsMember: (self endpointOf: 3))
]

{ #category : 'tests' }
GossipRealDevsTest >> testCHearsOfAAtAll [
	"The relay itself: A and C cannot reach each other, in either direction, and C knows A anyway - and what A says, so that what it says reaches C late but keeps reaching it."

	self addRelayMembers.
	self runTo: 30000.
	self assert: (self router isPartitionedFrom: (self addressOf: 1) to: (self addressOf: 3)).
	self assert: (self router isPartitionedFrom: (self addressOf: 3) to: (self addressOf: 1)).
	self assert: ((self gossiperOf: 3) knowsMember: (self endpointOf: 1)).
	self assert: (self member: 3 sees: 1 key: 'service.test') equals: 'member 1'
]

{ #category : 'tests' }
GossipRealDevsTest >> testMembersConvergeDespiteLostDatagrams [

	self router
		dropNextNMessagesBetween: (self addressOf: 1)
		and: (self addressOf: 2)
		count: 4.
	self addMember: 1.
	self addMember: 2.
	self runTo: 20000.
	self assert: ((self gossiperOf: 1) knowsMember: (self endpointOf: 2)).
	self assert: ((self gossiperOf: 2) knowsMember: (self endpointOf: 1)).
	self assert: (self member: 2 sees: 1 key: 'service.test') equals: 'member 1'.
	self assert: (self member: 1 sees: 2 key: 'service.test') equals: 'member 2'.
	self assert: self router droppedCount >= 4
]

{ #category : 'tests' }
GossipRealDevsTest >> testNothingIsSentOverTheThresholdInALossAndARestartRun [
	"What a deployment would see on /metrics: the counters of datagrams larger than the oversize threshold stay at 0 for every kind, in a run in which three members lose each other and one starts over."

	self playALossAndARestart.
	1 to: 3 do: [ :one | | snapshot |
		snapshot := (self gossiperOf: one) trafficSnapshot.
		#( 'syn' 'ack' 'ack2' ) do: [ :kind |
			self assert: (snapshot at: 'sent.' , kind , '.oversize') equals: 0 ].
		self assert: (snapshot at: 'sent.syn.datagrams') > 0.
		self assert: (snapshot at: 'dropped.foreign') equals: 0 ]
]

{ #category : 'tests' }
GossipRealDevsTest >> testTheHoleIsReal [
	"That A and C really cannot reach each other, in either direction - otherwise nothing here would say anything about relaying. Nothing of what C knows of A can have come from A: C never heard from it directly, so it has A's table from B, and the router dropped what A and C sent each other."

	self addRelayMembers.
	self runTo: 30000.
	self assert: (self router isPartitionedFrom: (self addressOf: 1) to: (self addressOf: 3)).
	self assert: (self router isPartitionedFrom: (self addressOf: 3) to: (self addressOf: 1)).
	self assert: self router droppedCount > 0
]

{ #category : 'tests' }
GossipRealDevsTest >> testThreeMembersGossipingOfTheirOwnAccordSurviveALossAndARestartInOneRun [
	"What is asked is what a reader would see: that the others stopped hearing from the third while it was cut off - their 'last seen' of it stands still, and it is not nil, because they had heard from it before - that afterwards everyone knows everyone and what each one says, and that what it said before the restart is replaced rather than kept."

	| seenWhileCut seenLater |
	self playALossAndARestart.
	seenWhileCut := (samples at: 19000) first at: 3.
	seenLater := (samples at: 21000) first at: 3.
	self assert: seenWhileCut notNil.
	self assert: seenLater equals: seenWhileCut.
	self assert: ((self gossiperOf: 1) lastSeenOfMember: (self endpointOf: 3)) > seenLater.
	1 to: 3 do: [ :one |
		1 to: 3 do: [ :member |
			self assert: ((self gossiperOf: one) knowsMember: (self endpointOf: member)).
			self assert: ((self gossiperOf: one) lastSeenOfMember: (self endpointOf: member)) notNil ] ].
	1 to: 2 do: [ :one |
		self assert: (self member: one sees: 3 key: 'service.after') equals: 'after'.
		self assert: (self member: one sees: 3 key: 'service.test') equals: nil ].
	self assert: (self member: 3 sees: 1 key: 'service.test') equals: 'member 1'.
	self assert: (self member: 3 sees: 2 key: 'service.test') equals: 'member 2'.
	self
		assert: ((self gossiperOf: 1) lastSeenOfMember: (GossipEndpoint address: #[ 10 0 0 99 ] port: 9001))
		equals: nil
]

{ #category : 'tests' }
GossipRealDevsTest >> testTwoRunsWithTheSameSeedAreTheSameRun [
	"The one thing that makes a scenario worth anything: what happened is the same the second time. Both runs are made here one after the other, and what is compared is everything that was seen - see #traceOfALossAndARestartRun."

	| first second |
	first := self traceOfALossAndARestartRun.
	self setUp.
	second := self traceOfALossAndARestartRun.
	self assert: second equals: first.
	self assert: (first at: 2) first > 100
]

{ #category : 'tests' }
GossipRealDevsTest >> testWithoutARestartTheGenerationStands [
	"The counter-test, so that the one above measures the restart and not the passing of rounds."

	| before |
	self addMember: 1.
	self addMember: 2.
	self sampleAt: 9000 of: [ before := (self gossiperOf: 1) generation ].
	self runTo: 30000.
	self assert: before notNil.
	self assert: (self gossiperOf: 1) generation equals: before.
	self assert: (self member: 2 sees: 1 key: 'service.test') equals: 'member 1'
]

{ #category : 'running' }
GossipRealDevsTest >> tombstonesHeld [
	"How many tombstones the three gossipers hold between them, of every member."

	^ (1 to: 3) inject: 0 into: [ :sum :one | | table |
		  table := (self gossiperOf: one) table.
		  sum
		  + (table addresses inject: 0 into: [ :inner :address |
				   inner + (table memberAt: address ifAbsent: [ nil ]) numberOfTombstones ]) ]
]

{ #category : 'running' }
GossipRealDevsTest >> traceOfALossAndARestartRun [
	"Everything that can tell two runs apart: what the run logged, what the router did with the datagrams, what each gossiper put on the wire and took off it, and what the members had seen of each other, second by second."

	self playALossAndARestart.
	^ {
		  (simulation log collect: [ :each | { each time. each kind. each componentName. each detail } ]) asArray.
		  { self router deliveredCount. self router droppedCount. self router unroutableCount }.
		  (gossipers keys asSortedCollection collect: [ :each | (self gossiperOf: each) trafficSnapshot associations asSortedCollection asArray ]) asArray.
		  (samples keys asSortedCollection collect: [ :each | samples at: each ]) asArray }
]

{ #category : 'running' }
GossipRealDevsTest >> whatEachMemberHasSeen [
	"For each of the first two members, when it last saw each of the three, by the clock of the model."

	^ (1 to: 2) collect: [ :one |
		  (1 to: 3) collect: [ :other |
			  (self gossiperOf: one) lastSeenOfMember: (self endpointOf: other) ] ]
]

{ #category : 'running' }
GossipRealDevsTest >> whoReadsTheDeletedKey [
	"The indices of the members whose gossiper holds the key of the first, in order."

	^ (1 to: 3) select: [ :one |
		  (self member: one sees: 1 key: 'service.gone') notNil ]
]
