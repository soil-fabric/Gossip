"
A seed that is given by an address other than the one its member publishes, with the scuttlebutt protocol. On a deployment the seeds are written as addresses and ports of the hosts (10.10.0.6:3700) while an image publishes what it is under the name of its host, resolved at start (alpha1 and the port mapped to its socket); a host may also be reached under more than one address. The seed list is only where a syn goes; who a member is, is what it says of itself in the datagram.

Three gossipers on the loopback network. Each publishes an endpoint of a SocketAddress, as an image does that resolved its name, and each is given as seeds three endpoints of ByteArray addresses and other ports that the network delivers to the same three gossipers, its own included. What is shown: one member per image and no other, none that is never refreshed, and the value a reader finds is what the member published. What is not shown: that a name resolves, that two real hosts route as the aliases do, and a UDP socket behind a port mapping.
"
Class {
	#name : 'GossipSeedAliasTest',
	#superclass : 'TestCase',
	#instVars : [
		'network',
		'start'
	],
	#category : 'Gossip-Tests',
	#package : 'Gossip-Tests'
}

{ #category : 'running' }
GossipSeedAliasTest >> identityTextOf: anIndex [
	"What the member number says it is: the address its name resolves to and the port mapped to its socket."

	^ '10.10.1.' , anIndex printString , ':' , (3700 + anIndex) printString
]

{ #category : 'running' }
GossipSeedAliasTest >> setUp [

	super setUp.
	start := DateAndTime year: 2026 month: 12 day: 14.
	network := GossipLoopbackNetwork new.
	1 to: 3 do: [ :index | | gossiper |
		gossiper := network
			            addGossiperNumber: index
			            protocol: #scuttlebutt
			            address: (SocketAddress fromDottedString: '10.10.1.' , index printString)
			            port: 3700 + index.
		gossiper stateAt: 'service.base' put: 'alpha' , index printString , ':3601'.
		gossiper random: (Random seed: index).
		gossiper clock: (GossipManualClock from: start) ].
	"The seeds as a deployment writes them: other addresses, other ports, the same three images."
	network gossipers do: [ :each |
		each seedNodes: ((1 to: 3) collect: [ :index | | seed |
				 seed := GossipEndpoint
					         address: { 10. 10. 0. index } asByteArray
					         port: 3700.
				 network addAlias: seed for: (network gossipers detect: [ :one |
						  one localEndpoint port = (3700 + index) ]).
				 seed ]) ]
]

{ #category : 'tests' }
GossipSeedAliasTest >> testEveryImageHoldsOneMemberPerImageAndNoneUnderTheSeedAddress [

	network roundsTimes: 12.
	network gossipers do: [ :each |
		self
			assert: each protocol table addresses asSet
			equals: ((1 to: 3) collect: [ :index | self identityTextOf: index ]) asSet.
		self assert: each memberEndpoints size equals: 3.
		self assert: (each trafficSnapshot at: 'dropped.foreign') equals: 0.
		self assert: (each trafficSnapshot at: 'dropped.unreadable') equals: 0 ]
]

{ #category : 'tests' }
GossipSeedAliasTest >> testNoMemberStandsStillAndLastSeenAdvances [

	| before |
	network roundsTimes: 12.
	before := network gossipers collect: [ :reader |
		          network gossipers collect: [ :member |
			          reader lastSeenOfMember: member localEndpoint ] ].
	network gossipers do: [ :each | each clock advanceBy: 1 minute ].
	network roundsTimes: 12.
	network gossipers withIndexDo: [ :reader :row |
		network gossipers withIndexDo: [ :member :column |
			self assert: ((before at: row) at: column) notNil.
			self
				assert: (reader lastSeenOfMember: member localEndpoint)
				> ((before at: row) at: column) ] ]
]

{ #category : 'tests' }
GossipSeedAliasTest >> testTheReaderFindsWhatTheMemberPublishedAndNotTheSeedAddress [

	network roundsTimes: 12.
	network gossipers do: [ :reader |
		network gossipers do: [ :member |
			self
				assert: (reader
						 valueOfKey: 'service.base'
						 atMember: member localEndpoint
						 ifAbsent: [ nil ])
				equals: 'alpha' , (member localEndpoint port - 3700) printString , ':3601' ].
		self
			assert: (reader
					 valueOfKey: 'service.base'
					 atMember: (GossipEndpoint address: #[ 10 10 0 1 ] port: 3700)
					 ifAbsent: [ #unknown ])
			equals: #unknown ]
]
