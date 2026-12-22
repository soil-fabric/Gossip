"
What a gossiper answers about its members: who they are, whether one is known, what a key holds there, what the version of a key is and when a member was last seen.
"

Class {
	#name : 'GossipReadersTest',
	#superclass : 'TestCase',
	#instVars : [
		'gossiper',
		'clock',
		'near',
		'far'
	],
	#category : 'Gossip-Tests',
	#package : 'Gossip-Tests'
}

{ #category : 'running' }
GossipReadersTest >> setUp [

	super setUp.
	clock := GossipManualClock from: (DateAndTime year: 2026 month: 12 day: 12).
	gossiper := Gossiper new
		            address: #[ 127 0 0 1 ];
		            port: 9001;
		            clock: clock;
		            yourself.
	near := GossipEndpoint address: #[ 127 0 0 1 ] port: 9002.
	far := GossipEndpoint address: #[ 127 0 0 1 ] port: 9003
]

{ #category : 'tests' }
GossipReadersTest >> testAKeyHoldsItsValueAtAMember [

	gossiper
		recordMember: near
		values: { ('service.base' -> 'a:1') } asDictionary
		seenAt: nil.
	self
		assert: (gossiper
				 valueOfKey: 'service.base'
				 atMember: near
				 ifAbsent: [ #absent ])
		equals: 'a:1'
]

{ #category : 'tests' }
GossipReadersTest >> testAKeyIsAbsentAtAnUnknownMemberAndAtAKnownOneAlike [

	gossiper
		recordMember: near
		values: { ('service.base' -> 'a:1') } asDictionary
		seenAt: nil.
	self
		assert: (gossiper
				 valueOfKey: 'service.base'
				 atMember: far
				 ifAbsent: [ #absent ])
		equals: #absent.
	self
		assert: (gossiper
				 valueOfKey: 'service.account'
				 atMember: near
				 ifAbsent: [ #absent ])
		equals: #absent
]

{ #category : 'tests' }
GossipReadersTest >> testAMemberIsAGossipEndpoint [

	gossiper recordMember: near values: Dictionary new seenAt: nil.
	self
		assert: gossiper memberEndpoints asArray
		equals: { near }.
	self assert: gossiper memberEndpoints anyOne class equals: GossipEndpoint
]

{ #category : 'tests' }
GossipReadersTest >> testAMemberNeverHeardFromIsKnownWithoutATimestamp [

	gossiper recordMember: near values: Dictionary new seenAt: nil.
	self assert: (gossiper knowsMember: near).
	self assert: (gossiper lastSeenOfMember: near) isNil
]

{ #category : 'tests' }
GossipReadersTest >> testAMemberNobodyMentionedIsNotKnown [

	self deny: (gossiper knowsMember: far).
	self assert: (gossiper lastSeenOfMember: far) isNil.
	self assertEmpty: gossiper memberEndpoints
]

{ #category : 'tests' }
GossipReadersTest >> testLastSeenIsTheMomentRecorded [

	| moment |
	moment := clock now - 40 seconds.
	gossiper recordMember: near values: Dictionary new seenAt: moment.
	self assert: (gossiper lastSeenOfMember: near) equals: moment
]

{ #category : 'tests' }
GossipReadersTest >> testOneRecordedMemberCanBeWrittenToAgain [
	"Recording adds to what the member holds and writes over the keys it names."

	gossiper
		recordMember: near
		values: { ('service.base' -> 'a:1'). ('busy' -> 2) } asDictionary
		seenAt: nil.
	gossiper
		recordMember: near
		values: { ('busy' -> 5) } asDictionary
		seenAt: clock now.
	self
		assert: (gossiper valueOfKey: 'busy' atMember: near ifAbsent: [ nil ])
		equals: 5.
	self
		assert: (gossiper
				 valueOfKey: 'service.base'
				 atMember: near
				 ifAbsent: [ nil ])
		equals: 'a:1'.
	self assert: (gossiper lastSeenOfMember: near) equals: clock now
]

{ #category : 'tests' }
GossipReadersTest >> testTheGossipersOwnEntryIsRecordedLikeAnyOther [

	gossiper
		recordMember: gossiper localEndpoint
		values: { ('busy' -> 3) } asDictionary
		seenAt: clock now.
	self assert: (gossiper knowsMember: gossiper localEndpoint).
	self
		assert: (gossiper
				 valueOfKey: 'busy'
				 atMember: gossiper localEndpoint
				 ifAbsent: [ nil ])
		equals: 3.
	self assert: (gossiper lastSeenOfMember: gossiper localEndpoint) equals: clock now
]

{ #category : 'tests' }
GossipReadersTest >> testTheKeysWithAPrefixComeWithTheirValuesAndTheKeyWhole [

	gossiper
		recordMember: near
		values: {
				('service.base' -> 'a:1').
				('service.account' -> 'b:2').
				('busy' -> 4) } asDictionary
		seenAt: nil.
	self
		assert: (gossiper valuesWithKeyPrefix: 'service.' atMember: near)
		equals: {
				('service.base' -> 'a:1').
				('service.account' -> 'b:2') } asDictionary.
	self assertEmpty: (gossiper valuesWithKeyPrefix: 'nothing.' atMember: near).
	self assertEmpty: (gossiper valuesWithKeyPrefix: 'service.' atMember: far)
]

{ #category : 'tests' }
GossipReadersTest >> testTheVersionOfAKeyMovesWhenItIsWrittenAndIsNilWhereNothingIsKnown [

	| first |
	self assert: (gossiper versionOfKey: 'busy' atMember: near) isNil.
	gossiper
		recordMember: near
		values: { ('busy' -> 2) } asDictionary
		seenAt: nil.
	first := gossiper versionOfKey: 'busy' atMember: near.
	self assert: first isInteger.
	self assert: (gossiper versionOfKey: 'other' atMember: near) isNil.
	gossiper
		recordMember: near
		values: { ('busy' -> 3) } asDictionary
		seenAt: nil.
	self
		assert: (gossiper versionOfKey: 'busy' atMember: near)
		equals: first + 1
]
