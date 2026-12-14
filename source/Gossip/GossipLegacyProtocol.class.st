"
The format this package has always spoken: a message is a Smalltalk object, and what travels is its STON, class names and all.

The messages, the state (GossipEndpoints, which the gossiper holds for this protocol) and the way a datagram is handled stand as they were, and a datagram written here is byte for byte what the gossiper wrote before protocols could be chosen. It is the protocol a gossiper has until it is given another, so that nothing changes on the wire for an image that is not asked to. What is new is only that the gossiper asks this object, and not the model, for what it does with it.
"
Class {
	#name : 'GossipLegacyProtocol',
	#superclass : 'GossipProtocol',
	#category : 'Gossip',
	#package : 'Gossip'
}

{ #category : 'accessing' }
GossipLegacyProtocol class >> protocolName [

	^ #legacy
]

{ #category : 'testing' }
GossipLegacyProtocol >> acceptsListValues [

	^ true
]

{ #category : 'gossiping' }
GossipLegacyProtocol >> beat [

	| state |
	state := self localEndpointState.
	state increaseHeartbeat.
	state seenAt: gossiper clock now
]

{ #category : 'testing' }
GossipLegacyProtocol >> canRemoveKeys [

	^ false
]

{ #category : 'encoding' }
GossipLegacyProtocol >> encode: aGossipMessage [

	^ STON toString: aGossipMessage
]

{ #category : 'reading members' }
GossipLegacyProtocol >> knowsMember: aGossipEndpoint [

	^ gossiper endpoints includesKey: aGossipEndpoint
]

{ #category : 'reading members' }
GossipLegacyProtocol >> lastSeenOfMember: aGossipEndpoint [

	^ (gossiper endpoints endpointStateAt: aGossipEndpoint ifAbsent: [ ^ nil ])
		  lastSeen
]

{ #category : 'accessing' }
GossipLegacyProtocol >> localEndpointState [

	^ gossiper endpoints
		  endpointStateAt: gossiper localEndpoint
		  ifAbsentPut: [
			  gossiper log:
				  'this incarnation is generation ' , gossiper generation printString.
			  GossipEndpointState new
				  endpoint: gossiper localEndpoint;
				  generation: gossiper generation;
				  yourself ]
]

{ #category : 'reading members' }
GossipLegacyProtocol >> memberEndpoints [

	^ gossiper endpoints keys
]

{ #category : 'instance creation' }
GossipLegacyProtocol >> newSynMessageFrom: aSenderOrNil digests: aCollection [
	"The message that opens a round."

	^ GossipSynMessage new
		  sender: aSenderOrNil;
		  digests: aCollection;
		  yourself
]

{ #category : 'accessing' }
GossipLegacyProtocol >> ownValueOfKey: aString [

	^ (self localEndpointState applicationStateAt: aString) value
]

{ #category : 'decoding' }
GossipLegacyProtocol >> process: aMessage from: anEndpoint [

	aMessage processIn: gossiper from: anEndpoint
]

{ #category : 'decoding' }
GossipLegacyProtocol >> receive: aString from: anEndpoint [

	gossiper
		receivedMessage: (STON fromString: aString)
		from: anEndpoint
]

{ #category : 'test support' }
GossipLegacyProtocol >> recordMember: aGossipEndpoint values: aDictionary seenAt: aDateAndTimeOrNil [

	| state |
	state := aGossipEndpoint = gossiper localEndpoint
		         ifTrue: [ self localEndpointState ]
		         ifFalse: [
			         gossiper endpoints
				         endpointStateAt: aGossipEndpoint
				         ifAbsentPut: [
					         GossipEndpointState new
						         endpoint: aGossipEndpoint;
						         yourself ] ].
	aDictionary keysAndValuesDo: [ :key :value |
		state applicationStateAt: key put: value ].
	aDateAndTimeOrNil ifNotNil: [ state seenAt: aDateAndTimeOrNil ]
]

{ #category : 'gossiping' }
GossipLegacyProtocol >> removeOwnKey: aString [

	^ self error: 'the protocol legacy cannot delete a key'
]

{ #category : 'gossiping' }
GossipLegacyProtocol >> restart [

	gossiper forgetEndpoints
]

{ #category : 'gossiping' }
GossipLegacyProtocol >> synMessageFrom: aSenderOrNil [

	^ self
		  newSynMessageFrom: aSenderOrNil
		  digests: gossiper endpoints digests
]

{ #category : 'encoding' }
GossipLegacyProtocol >> trafficKindOf: aMessage [

	^ aMessage trafficKind
]

{ #category : 'reading members' }
GossipLegacyProtocol >> valueOfKey: aString atMember: aGossipEndpoint ifAbsent: aBlock [

	| state |
	state := gossiper endpoints
		         endpointStateAt: aGossipEndpoint
		         ifAbsent: [ ^ aBlock value ].
	^ (state allStates applicationStates
		   at: aString
		   ifAbsent: [ ^ aBlock value ]) value
]

{ #category : 'reading members' }
GossipLegacyProtocol >> valuesWithKeyPrefix: aString atMember: aGossipEndpoint [

	| values state |
	values := Dictionary new.
	state := gossiper endpoints
		         endpointStateAt: aGossipEndpoint
		         ifAbsent: [ ^ values ].
	state allStates applicationStates keysAndValuesDo: [ :key :each |
		(key beginsWith: aString) ifTrue: [ values at: key put: each value ] ].
	^ values
]

{ #category : 'test support' }
GossipLegacyProtocol >> versionOfKey: aString atMember: aGossipEndpoint [

	| state |
	state := gossiper endpoints
		         endpointStateAt: aGossipEndpoint
		         ifAbsent: [ ^ nil ].
	^ (state allStates applicationStates at: aString ifAbsent: [ ^ nil ])
		  version
]

{ #category : 'gossiping' }
GossipLegacyProtocol >> writeOwnKey: aString value: anObject [

	self localEndpointState applicationStateAt: aString put: anObject
]
