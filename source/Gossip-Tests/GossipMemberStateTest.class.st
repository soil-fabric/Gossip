"
What one member is in the model of the scuttlebutt protocol: two counters that do not touch, and keys that carry their version.
"
Class {
	#name : 'GossipMemberStateTest',
	#superclass : 'TestCase',
	#instVars : [
		'member'
	],
	#category : 'Gossip-Tests',
	#package : 'Gossip-Tests'
}

{ #category : 'running' }
GossipMemberStateTest >> setUp [

	super setUp.
	member := GossipMemberState address: '10.0.0.1:4001' generation: 7
]

{ #category : 'tests' }
GossipMemberStateTest >> testADeltaCarriesWhatIsAboveTheVersionInAscendingOrder [
	| delta |
	member setKey: 'c' value: 3.
	member setKey: 'a' value: 1.
	member setKey: 'b' value: 2.
	delta := member deltaAfter: 1.
	self
		assert: delta
		equals: {
				'10.0.0.1:4001'.
				7.
				0.
				1.
				3.
				0.
				{ { 'a'. 2. 1 }. { 'b'. 3. 2 } } }
]

{ #category : 'tests' }
GossipMemberStateTest >> testADeltaFromTheStartCarriesEverything [
	member setKey: 'a' value: 1.
	member setKey: 'b' value: nil.
	self
		assert: (member deltaAfter: 0) last
		equals: { { 'a'. 1. 1 }. { 'b'. 2. nil } }
]

{ #category : 'tests' }
GossipMemberStateTest >> testADigestHasFiveFields [
	member setKey: 'a' value: 1.
	member beat.
	member beat.
	self
		assert: member digest
		equals: { '10.0.0.1:4001'. 7. 2. 1. 0 }
]

{ #category : 'tests' }
GossipMemberStateTest >> testAHeartbeatThatDoesNotMoveItIsNotMovement [
	self assert: (member catchHeartbeatUpTo: 4).
	self deny: (member catchHeartbeatUpTo: 4).
	self deny: (member catchHeartbeatUpTo: 2).
	self assert: member heartbeat equals: 4
]

{ #category : 'tests' }
GossipMemberStateTest >> testAKeyAbsentHasNoVersionAndNoValue [
	self assert: (member versionOfKey: 'a') isNil.
	self assert: (member valueOfKey: 'a' ifAbsent: [ #absent ]) equals: #absent.
	member setKey: 'a' value: nil.
	self assert: (member valueOfKey: 'a' ifAbsent: [ #absent ]) isNil
]

{ #category : 'tests' }
GossipMemberStateTest >> testAValueIsHeldAsATreeOfItsOwn [

	| shared state |
	shared := { 1. { 2 }. Dictionary new at: 'k' put: { 3 }; yourself }.
	state := GossipMemberState address: '10.0.0.1:4001' generation: 1.
	state setKey: 'one' value: shared.
	state setKey: 'two' value: { shared. shared } version: 5.
	self assert: (state valueOfKey: 'one' ifAbsent: [ nil ]) equals: shared.
	self deny: (state valueOfKey: 'one' ifAbsent: [ nil ]) == shared.
	self deny: (state valueOfKey: 'one' ifAbsent: [ nil ]) second == shared second.
	self
		deny: (state valueOfKey: 'two' ifAbsent: [ nil ]) first
		== (state valueOfKey: 'two' ifAbsent: [ nil ]) second
]

{ #category : 'tests' }
GossipMemberStateTest >> testTheHeartbeatAndTheVersionsAreTwoCounters [
	member beat.
	member beat.
	self assert: member maxVersion equals: 0.
	self assert: (member setKey: 'a' value: 1) equals: 1.
	self assert: (member setKey: 'a' value: 1) equals: 2.
	self assert: member heartbeat equals: 2.
	self assert: (member versionOfKey: 'a') equals: 2
]

{ #category : 'tests' }
GossipMemberStateTest >> testTheMirrorOfTheCounterNeverGoesDown [
	member raiseMaxVersionTo: 9.
	member raiseMaxVersionTo: 4.
	member raiseLastGcVersionTo: 3.
	member raiseLastGcVersionTo: 1.
	self assert: member maxVersion equals: 9.
	self assert: member lastGcVersion equals: 3
]
