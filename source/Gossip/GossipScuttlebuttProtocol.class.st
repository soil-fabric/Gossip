"
The format of the Scuttlebutt rebuild: a message is plain data, an Array in STON, and carries no class name.

    [ formatVersion, cluster, kind, sender, ... ]

The first four places are the head and stay as they are whatever comes after. The format version is an Integer, 2 here; the format of the other protocol has no version and is counted as 1. The cluster is a String, the kind is 'syn', 'ack' or 'ack2', the sender is the endpoint as a String 'a.b.c.d:port' or nil for an observer, which is answered where its datagram came from. What follows depends on the kind, and each part is an Array of its own:

    syn   [ ..., digests ]
    ack   [ ..., digests, deltas ]
    ack2  [ ..., deltas ]
    digest [ endpoint, generation, version ]
    delta  [ endpoint, generation, heartbeatVersion, entries ]
    entry  [ key, version, value ]

A later field is added at the end of a digest or a delta, and a part that is new after the existing ones, so that no place of the head moves.

In this step it is the same protocol as the other one in everything but the wire. The messages are the same objects over the same state, so what is written is the digests and the application states a message holds today, and what is read is turned back into those objects. Because of that a value has to be plain data - a String, an Integer, a Boolean, nil, an Array or a Dictionary of these. A value that is not is refused when it is written (Gossiper>>stateAt:put:), and a GossipListValue is not supported at all.

A datagram that is in the other format, in another format version or of another cluster is thrown away: counted (GossipTraffic>>recordDroppedForeign) and logged once for each sender that sent it, not once for each datagram. The format of the other protocol is recognised without being read: it never starts with an opening bracket.
"
Class {
	#name : 'GossipScuttlebuttProtocol',
	#superclass : 'GossipProtocol',
	#instVars : [
		'discardedSenders'
	],
	#category : 'Gossip',
	#package : 'Gossip'
}

{ #category : 'accessing' }
GossipScuttlebuttProtocol class >> formatVersion [
	"The first place of every message. 1 is the format with no version at all, the
	one the legacy protocol writes."

	^ 2
]

{ #category : 'accessing' }
GossipScuttlebuttProtocol class >> protocolName [

	^ #scuttlebutt
]

{ #category : 'testing' }
GossipScuttlebuttProtocol >> acceptsListValues [

	^ false
]

{ #category : 'decoding' }
GossipScuttlebuttProtocol >> addressFrom: aByteArray [
	"The bytes of an address as the kind of address this gossiper has itself. A
	SocketAddress and a ByteArray with the same bytes are equal but have different
	hashes, and an endpoint is a key of the table: one read as the other kind would
	never be found, and the member would be known twice. The legacy format keeps the
	class on the wire; here the cluster is taken to use one kind."

	^ gossiper localEndpoint address class withAll: aByteArray
]

{ #category : 'accessing' }
GossipScuttlebuttProtocol >> checkValue: aValue ofKey: aKey [

	(self isPlainValue: aValue) ifFalse: [
		self error: 'the value of ' , aKey printString , ' is a '
			, aValue class name
			, ', and this protocol carries plain data only: a String, an Integer, a Boolean, nil, an Array or a Dictionary of these' ]
]

{ #category : 'decoding' }
GossipScuttlebuttProtocol >> deltaFrom: anArray [

	| states |
	states := Dictionary new.
	(anArray at: 4) do: [ :entry |
		states
			at: (entry at: 1)
			put: (GossipApplicationState new
					 maxVersion: (entry at: 2);
					 value: (entry at: 3);
					 yourself) ].
	^ GossipEndpointStateDelta new
		  heartbeatState: (GossipHeartbeatState new
				   generation: (anArray at: 2);
				   version: (anArray at: 3);
				   yourself);
		  applicationStates: states;
		  yourself
]

{ #category : 'decoding' }
GossipScuttlebuttProtocol >> deltasFrom: anArray [

	| deltas |
	deltas := Dictionary new.
	anArray do: [ :each |
		deltas at: (self endpointFrom: (each at: 1)) put: (self deltaFrom: each) ].
	^ deltas
]

{ #category : 'decoding' }
GossipScuttlebuttProtocol >> digestsFrom: anArray [

	^ (anArray collect: [ :each |
		   GossipDigest
			   endpoint: (self endpointFrom: (each at: 1))
			   generation: (each at: 2)
			   version: (each at: 3) ]) asOrderedCollection
]

{ #category : 'decoding' }
GossipScuttlebuttProtocol >> discard: aReason from: anEndpoint [
	"Counted every time, said once for each sender. A sender that is configured
	wrongly sends every second, and a line a second is what the log of this package
	was cleared of on 2026-09-23."

	| sender |
	gossiper traffic recordDroppedForeign.
	sender := anEndpoint printString.
	(discardedSenders includes: sender) ifTrue: [ ^ self ].
	discardedSenders size >= self rememberedSenderLimit ifTrue: [
		discardedSenders := Set new ].
	discardedSenders add: sender.
	gossiper log: 'dropped a datagram from ' , sender , ': ' , aReason
		, '; later ones from it are dropped without a line'
]

{ #category : 'encoding' }
GossipScuttlebuttProtocol >> encode: aGossipMessage [

	| kind parts |
	kind := aGossipMessage trafficKind.
	parts := kind == #syn
		         ifTrue: [ { (self wireDigestsOf: aGossipMessage digests) } ]
		         ifFalse: [
			         kind == #ack
				         ifTrue: [
					         {
						         (self wireDigestsOf: aGossipMessage digests).
						         (self wireDeltasOf: aGossipMessage delta) } ]
				         ifFalse: [
					         kind == #ack2
						         ifTrue: [ { (self wireDeltasOf: aGossipMessage delta) } ]
						         ifFalse: [
							         ^ self error: 'this protocol cannot write a '
								           , aGossipMessage class name ] ] ].
	^ STON toString: {
			  self class formatVersion.
			  gossiper cluster.
			  kind asString.
			  (aGossipMessage sender ifNotNil: [ :each | self wireEndpoint: each ]) }
		  , parts
]

{ #category : 'decoding' }
GossipScuttlebuttProtocol >> endpointFrom: aString [

	| colon |
	colon := aString lastIndexOf: $:.
	colon = 0 ifTrue: [ ^ self error: 'not an endpoint: ' , aString printString ].
	^ GossipEndpoint
		  address: (self addressFrom: (((aString copyFrom: 1 to: colon - 1)
				     substrings: '.') collect: #asInteger) asByteArray)
		  port: (aString copyFrom: colon + 1 to: aString size) asInteger
]

{ #category : 'initialization' }
GossipScuttlebuttProtocol >> initialize [

	super initialize.
	discardedSenders := Set new
]

{ #category : 'testing' }
GossipScuttlebuttProtocol >> isPlainValue: anObject [

	anObject isNil ifTrue: [ ^ true ].
	(anObject == true or: [ anObject == false ]) ifTrue: [ ^ true ].
	(anObject isInteger or: [ anObject isString ]) ifTrue: [ ^ true ].
	anObject class == Array ifTrue: [
		^ anObject allSatisfy: [ :each | self isPlainValue: each ] ].
	anObject class == Dictionary ifTrue: [
		anObject keysAndValuesDo: [ :key :value |
			((self isPlainValue: key) and: [ self isPlainValue: value ])
				ifFalse: [ ^ false ] ].
		^ true ].
	^ false
]

{ #category : 'decoding' }
GossipScuttlebuttProtocol >> messageFrom: anArray [
	"The message a datagram says, as the objects the gossiper handles."

	| kind sender |
	kind := anArray at: 3.
	sender := (anArray at: 4) ifNotNil: [ :each | self endpointFrom: each ].
	kind = 'syn' ifTrue: [
		^ self
			  newSynMessageFrom: sender
			  digests: (self digestsFrom: (anArray at: 5)) ].
	kind = 'ack' ifTrue: [
		^ GossipAckMessage new
			  sender: sender;
			  digests: (self digestsFrom: (anArray at: 5));
			  delta: (self deltasFrom: (anArray at: 6));
			  yourself ].
	kind = 'ack2' ifTrue: [
		^ GossipAck2Message new
			  sender: sender;
			  delta: (self deltasFrom: (anArray at: 5));
			  yourself ].
	^ self error: 'unknown kind of message ' , kind printString
]

{ #category : 'decoding' }
GossipScuttlebuttProtocol >> receive: aString from: anEndpoint [

	| array |
	(aString notEmpty and: [ aString first = $[ ]) ifFalse: [
		^ self discard: 'it is not in the plain format' from: anEndpoint ].
	array := STON fromString: aString.
	(array class == Array and: [ array size >= 4 ]) ifFalse: [
		^ self error: 'not a gossip message' ].
	array first = self class formatVersion ifFalse: [
		^ self
			  discard: 'format version ' , array first printString , ' is not '
				  , self class formatVersion printString
			  from: anEndpoint ].
	(array at: 2) = gossiper cluster ifFalse: [
		^ self
			  discard: 'cluster ' , (array at: 2) printString , ' is not '
				  , gossiper cluster printString
			  from: anEndpoint ].
	gossiper receivedMessage: (self messageFrom: array) from: anEndpoint
]

{ #category : 'decoding' }
GossipScuttlebuttProtocol >> rememberedSenderLimit [
	"How many senders are remembered as already said. Past it the memory starts
	over: a line said twice is better than a set that grows with whatever sends."

	^ 256
]

{ #category : 'encoding' }
GossipScuttlebuttProtocol >> wireDeltaFor: aDelta of: anEndpoint [

	| entries heartbeat |
	heartbeat := aDelta heartbeatState.
	entries := aDelta applicationStates associations
		           sorted: [ :a :b | a value version <= b value version ].
	^ {
		  (self wireEndpoint: anEndpoint).
		  heartbeat generation.
		  heartbeat version.
		  (entries collect: [ :each |
			   self checkValue: each value value ofKey: each key.
			   {
				   each key.
				   each value version.
				   each value value } ]) asArray }
]

{ #category : 'encoding' }
GossipScuttlebuttProtocol >> wireDeltasOf: aDictionary [

	^ (aDictionary associations collect: [ :each |
		   self wireDeltaFor: each value of: each key ]) asArray
]

{ #category : 'encoding' }
GossipScuttlebuttProtocol >> wireDigestsOf: aCollection [

	^ (aCollection collect: [ :each |
		   {
			   (self wireEndpoint: each endpoint).
			   each generation.
			   each version } ]) asArray
]

{ #category : 'encoding' }
GossipScuttlebuttProtocol >> wireEndpoint: anEndpoint [

	^ anEndpoint printString
]
