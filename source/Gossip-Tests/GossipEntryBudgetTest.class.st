"
The budget of a gossiper and what it keeps out at the time of writing: an entry that no datagram of the budget can carry is refused when it is written, by the scuttlebutt protocol and by no other, and one that a datagram can carry just is not.
"
Class {
	#name : 'GossipEntryBudgetTest',
	#superclass : 'TestCase',
	#instVars : [
		'gossiper'
	],
	#category : 'Gossip-Tests',
	#package : 'Gossip-Tests'
}

{ #category : 'private' }
GossipEntryBudgetTest >> gossiperOfProtocol: aName [

	^ TestGossiper new
		  address: #[ 10 0 0 1 ];
		  port: 4001;
		  protocolName: aName;
		  cluster: 'alpha';
		  yourself
]

{ #category : 'running' }
GossipEntryBudgetTest >> setUp [

	super setUp.
	gossiper := self gossiperOfProtocol: #scuttlebutt
]

{ #category : 'private' }
GossipEntryBudgetTest >> sizeOfEmptyEntry [
	"What the smallest ack takes for the key 'big' with a value of no characters at all; every character of the value adds one."

	^ gossiper protocol sizeOfAckCarryingKey: 'big' value: ''
]

{ #category : 'tests' }
GossipEntryBudgetTest >> testALegacyGossiperTakesWhatTheOtherRefuses [

	| legacy |
	legacy := self gossiperOfProtocol: #legacy.
	legacy stateAt: 'big' put: (String new: 5000 withAll: $x).
	self assert: (legacy stateAt: 'big') size equals: 5000
]

{ #category : 'tests' }
GossipEntryBudgetTest >> testARefusedEntryLeavesNothingBehind [

	| before |
	gossiper stateAt: 'small' put: 1.
	before := gossiper versionOfKey: 'small' atMember: gossiper localEndpoint.
	self
		should: [ gossiper stateAt: 'big' put: (String new: 2000 withAll: $x) ]
		raise: GossipEntryTooLarge.
	self should: [ gossiper stateAt: 'big' ] raise: KeyNotFound.
	self
		assert: (gossiper versionOfKey: 'small' atMember: gossiper localEndpoint)
		equals: before.
	gossiper stateAt: 'next' put: 2.
	self
		assert: (gossiper versionOfKey: 'next' atMember: gossiper localEndpoint)
		equals: before + 1
]

{ #category : 'tests' }
GossipEntryBudgetTest >> testAValueThatIsNotPlainIsStillRefusedAsBefore [

	self
		should: [ gossiper stateAt: 'date' put: DateAndTime now ]
		raise: Error
		whoseDescriptionIncludes: 'plain data'
		description: 'not plain'
]

{ #category : 'tests' }
GossipEntryBudgetTest >> testTheBudgetIs1200UnlessItIsSet [

	self assert: gossiper budget equals: 1200.
	gossiper budget: 600.
	self assert: gossiper budget equals: 600
]

{ #category : 'tests' }
GossipEntryBudgetTest >> testTheErrorSaysWhichEntryDidNotFitAndHowLargeItIs [

	| error |
	error := [ gossiper stateAt: 'big' put: (String new: 2000 withAll: $x).
	          nil ] on: GossipEntryTooLarge do: [ :each | each ].
	self assert: error key equals: 'big'.
	self assert: error budget equals: 1200.
	self assert: error size equals: self sizeOfEmptyEntry + 2000.
	self assert: (error messageText includesSubstring: 'big').
	self assert: (error messageText includesSubstring: error size printString)
]

{ #category : 'tests' }
GossipEntryBudgetTest >> testTheLargestEntryThatFitsIsWrittenAndOneCharacterMoreIsNot [

	| fitting |
	fitting := gossiper budget - self sizeOfEmptyEntry.
	gossiper stateAt: 'big' put: (String new: fitting withAll: $x).
	self assert: (gossiper stateAt: 'big') size equals: fitting.
	self
		should: [ gossiper stateAt: 'big' put: (String new: fitting + 1 withAll: $x) ]
		raise: GossipEntryTooLarge.
	self assert: (gossiper stateAt: 'big') size equals: fitting
]

{ #category : 'tests' }
GossipEntryBudgetTest >> testTheLimitFollowsTheBudgetOfTheGossiper [

	gossiper budget: 300.
	gossiper stateAt: 'big' put: (String new: 300 - self sizeOfEmptyEntry withAll: $y).
	self
		should: [
			gossiper stateAt: 'big' put: (String new: 300 - self sizeOfEmptyEntry + 1 withAll: $y) ]
		raise: GossipEntryTooLarge
]

{ #category : 'tests' }
GossipEntryBudgetTest >> testTheLimitIsTheSizeOfAnAckWithTheWidestNumbersAndEndpoints [
	"The ack that carries the entry may be that of a member with a longer endpoint than the writer's, and the heartbeat and the versions grow: the limit is measured for the widest."

	| ack |
	gossiper stateAt: 'a' put: 'b'.
	ack := {
		       2.
		       'alpha'.
		       'ack'.
		       '255.255.255.255:65535'.
		       #(  ).
		       { {
			        '255.255.255.255:65535'.
			        gossiper generation.
			        9999999999.
			        2.
			        2.
			        2.
			        { { 'k'. 2. 'v' } } } } }.
	self
		assert: (gossiper protocol sizeOfAckCarryingKey: 'k' value: 'v')
		equals: (STON toString: ack) size
]
