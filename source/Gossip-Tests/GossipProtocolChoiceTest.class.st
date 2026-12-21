"
Choosing the protocol a gossiper speaks, and the cluster it belongs to.
"

Class {
	#name : 'GossipProtocolChoiceTest',
	#superclass : 'TestCase',
	#instVars : [
		'gossiper'
	],
	#category : 'Gossip-Tests',
	#package : 'Gossip-Tests'
}

{ #category : 'running' }
GossipProtocolChoiceTest >> setUp [

	super setUp.
	gossiper := Gossiper new
		            address: #[ 127 0 0 1 ];
		            port: 9141;
		            duration: 1 hour;
		            yourself
]

{ #category : 'running' }
GossipProtocolChoiceTest >> tearDown [

	gossiper stop.
	super tearDown
]

{ #category : 'tests' }
GossipProtocolChoiceTest >> testAClusterIsAString [

	self assert: gossiper cluster equals: 'default'.
	gossiper cluster: 'alpha'.
	self assert: gossiper cluster equals: 'alpha'.
	self should: [ gossiper cluster: #( 1 ) ] raise: Error
]

{ #category : 'tests' }
GossipProtocolChoiceTest >> testAProtocolIsChosenByName [

	gossiper protocolName: #scuttlebutt.
	self assert: gossiper protocolName equals: #scuttlebutt.
	self assert: gossiper protocol class equals: GossipScuttlebuttProtocol.
	self assert: gossiper protocol gossiper identicalTo: gossiper.
	gossiper protocolName: 'legacy'.
	self assert: gossiper protocolName equals: #legacy
]

{ #category : 'tests' }
GossipProtocolChoiceTest >> testAnUnknownNameIsAnErrorWhenItIsSet [
	"Where it is set, not at the first datagram - and what was chosen before stands."

	gossiper protocolName: #scuttlebutt.
	self
		should: [ gossiper protocolName: #gossipy ]
		raise: Error
		whoseDescriptionIncludes: 'gossipy'
		description: 'the error names what was asked for'.
	self assert: gossiper protocolName equals: #scuttlebutt.
	self should: [ gossiper protocolName: nil ] raise: Error
]

{ #category : 'tests' }
GossipProtocolChoiceTest >> testScuttlebuttIsSpokenUntilAnotherIsChosen [

	self assert: gossiper protocolName equals: #scuttlebutt.
	self assert: gossiper protocol class equals: GossipScuttlebuttProtocol
]

{ #category : 'tests' }
GossipProtocolChoiceTest >> testTheNamesAreWhatCanBeChosen [

	self
		assert: GossipProtocol names asArray
		equals: #( #legacy #scuttlebutt )
]

{ #category : 'tests' }
GossipProtocolChoiceTest >> testTheProtocolIsNotChangedWhileTheGossiperRuns [

	gossiper start.
	self should: [ gossiper protocolName: #legacy ] raise: Error.
	self assert: gossiper protocolName equals: #scuttlebutt
]
