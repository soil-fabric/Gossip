"
GossipRealDevsTest for the scuttlebutt protocol, and the runs that only it can make, those with a deletion. The grace period of a tombstone is 20 seconds of model time here, so that a run which goes past it is a minute long and not a quarter of an hour.
"
Class {
	#name : 'GossipRealScuttlebuttDevsTest',
	#superclass : 'GossipRealDevsTest',
	#category : 'Gossip-Simulation-Tests',
	#package : 'Gossip-Simulation-Tests'
}

{ #category : 'running' }
GossipRealScuttlebuttDevsTest >> addFirstMemberDeletingItsKeyAt: milliseconds [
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
GossipRealScuttlebuttDevsTest >> newGossiper: aGossiperClass index: anIndex publishing: associations [

	| gossiper |
	gossiper := super
		            newGossiper: aGossiperClass
		            index: anIndex
		            publishing: associations.
	gossiper tombstoneGracePeriod: 20 seconds.
	^ gossiper
]

{ #category : 'running' }
GossipRealScuttlebuttDevsTest >> playADeletionWhileAMemberIsCutOffLongerThanTheGrace [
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
GossipRealScuttlebuttDevsTest >> playALossARestartAndADeletion [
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

{ #category : 'accessing' }
GossipRealScuttlebuttDevsTest >> protocolName [

	^ #scuttlebutt
]

{ #category : 'tests' }
GossipRealScuttlebuttDevsTest >> testAKeyDeletedWhileAMemberIsCutOffLongerThanTheGraceComesBackAtNoMember [

	self playADeletionWhileAMemberIsCutOffLongerThanTheGrace.
	self assert: (samples at: 11000) equals: #( 1 2 3 ).
	self assert: (samples at: 39000) equals: #( 3 ).
	40000 to: 59000 by: 1000 do: [ :time |
		self deny: ((samples at: time) includesAny: #( 1 2 )) ].
	self assert: (samples at: 59000) equals: #(  )
]

{ #category : 'tests' }
GossipRealScuttlebuttDevsTest >> testALossARestartAndADeletionInOneRunLeaveNoKeyAndNoTombstone [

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

{ #category : 'running' }
GossipRealScuttlebuttDevsTest >> tombstonesHeld [
	"How many tombstones the three gossipers hold between them, of every member."

	^ (1 to: 3) inject: 0 into: [ :sum :one | | table |
		  table := (self gossiperOf: one) protocol table.
		  sum
		  + (table addresses inject: 0 into: [ :inner :address |
				   inner + (table memberAt: address ifAbsent: [ nil ]) numberOfTombstones ]) ]
]

{ #category : 'running' }
GossipRealScuttlebuttDevsTest >> whoReadsTheDeletedKey [
	"The indices of the members whose gossiper holds the key of the first, in order."

	^ (1 to: 3) select: [ :one |
		  (self member: one sees: 1 key: 'service.gone') notNil ]
]
