"
The cluster a gossiper belongs to.
"

Class {
	#name : 'GossipClusterNameTest',
	#superclass : 'TestCase',
	#instVars : [
		'gossiper'
	],
	#category : 'Gossip-Tests',
	#package : 'Gossip-Tests'
}

{ #category : 'running' }
GossipClusterNameTest >> setUp [

	super setUp.
	gossiper := Gossiper new
		            address: #[ 127 0 0 1 ];
		            port: 9141;
		            duration: 1 hour;
		            yourself
]

{ #category : 'running' }
GossipClusterNameTest >> tearDown [

	gossiper stop.
	super tearDown
]

{ #category : 'tests' }
GossipClusterNameTest >> testAClusterIsAString [

	self assert: gossiper cluster equals: 'default'.
	gossiper cluster: 'alpha'.
	self assert: gossiper cluster equals: 'alpha'.
	self should: [ gossiper cluster: #( 1 ) ] raise: Error
]
