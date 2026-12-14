"
The Scuttlebutt rebuild: a message is plain data, an Array in STON, and carries no class name, and the state behind it is a model of its own (GossipMemberTable).

    [ formatVersion, cluster, kind, sender, ... ]

The first four places are the head and stay as they are whatever comes after. The format version is an Integer, 2 here; the format of the other protocol has no version and is counted as 1. The cluster is a String, the kind is 'syn', 'ack' or 'ack2', the sender is the endpoint as a String 'a.b.c.d:port' or nil for an observer, which is answered where its datagram came from. What follows depends on the kind, and each part is an Array of its own:

    syn    [ ..., digests, held ]
    ack    [ ..., digests, deltas ]
    ack2   [ ..., deltas ]
    digest [ endpoint, generation, heartbeat, maxVersion, lastGcVersion ]
    delta  [ endpoint, generation, heartbeat, fromVersionExcluded, maxVersion, lastGcVersion, entries ]
    entry  [ key, version, value ] for a key that is set, [ key, version ] for a key that was deleted (a tombstone)

A later field is added at the end of a digest or a delta, and a part that is new after the existing ones, so that no place of the head moves. No stage speaks this protocol yet, which is why the format may change without a new format version until one does.

A datagram has a budget (Gossiper>>budget, 1200 bytes unless set): the length of the text of every message, head included, is counted exactly while it is put together (GossipPacker) and is never over it, whatever the cluster holds.
 - A syn names this image's own digest and then as many of the others as fit, drawn each time, and says in its last place, held, how many members this image holds. When that is the number of digests the syn is complete; a member that a complete syn does not mention is one its sender does not know, and the answer carries it from the start. A syn that names fewer is incomplete, and a member it does not mention is left alone: it may be known to the sender and only not drawn. A digest of a member that the receiver does not know is asked for in either case. The syn of an observer, which names no sender, is always taken as complete whatever its last place says: an observer is in no table and hears no syns, so nobody else would ever tell it of a member it did not name, and everything it leaves out is sent from the start, over several rounds as for any newcomer.
 - An ack takes the requests first but no more than half of the budget while deltas are owed, then the deltas; an ack2 takes deltas. The deltas are packed in the order of what the other side lacks, those it does not know first, and a delta that does not fit is cut after its last entry that does, with the version of that entry as its maxVersion. A member whose first entry does not fit is left out and the next is tried. What is left out is asked for again, by the next syn.
 - A key whose entry would not fit the smallest ack that can carry it is refused when it is written (GossipEntryTooLarge).
 - A key is deleted with Gossiper>>removeStateAt:, which leaves a tombstone, an entry of two places, [ key, version ]. It is kept for the grace period of the gossiper by each image that learns of it and then cleared away, and the lastGcVersion of the member rises to its version; whoever stands behind that mark is sent the state from the start. No time travels. A key that is not there, or is deleted already, is not deleted again and counts no version. The protocol legacy cannot delete (#canRemoveKeys).

A message is that Array and nothing else: it is built here, written by STON, read back by STON and compared here, with no object of this package in between (the message classes and GossipEndpoints are the other protocol's). The heartbeat is a counter of its own and travels in the digests; a delta carries the heartbeat its member has, to be read like that of a digest, but a heartbeat alone never makes one. A value has to be plain data - a String, an Integer, a Boolean, nil, an Array or a Dictionary of these. A value that is not is refused when it is written (Gossiper>>stateAt:put:), and a GossipListValue is not supported at all.

A datagram that is in the other format, in another format version or of another cluster is thrown away: counted (GossipTraffic>>recordDroppedForeign) and logged once for each sender that sent it, not once for each datagram. The format of the other protocol is recognised without being read: it never starts with an opening bracket.
"
Class {
	#name : 'GossipScuttlebuttProtocol',
	#superclass : 'GossipProtocol',
	#instVars : [
		'discardedSenders',
		'table'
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

{ #category : 'accessing' }
GossipScuttlebuttProtocol class >> widestEndpointText [
	"The longest an endpoint can be written: four numbers of three digits and a port of five."

	^ '255.255.255.255:65535'
]

{ #category : 'accessing' }
GossipScuttlebuttProtocol class >> widestHeartbeat [
	"A heartbeat of ten digits, which a member that beats once a second reaches after three hundred years."

	^ 9999999999
]

{ #category : 'testing' }
GossipScuttlebuttProtocol >> acceptsListValues [

	^ false
]

{ #category : 'decoding' }
GossipScuttlebuttProtocol >> addressFrom: aByteArray [
	"The bytes of an address as the kind of address this gossiper has itself. A
	SocketAddress and a ByteArray with the same bytes are equal but have different
	hashes, and an endpoint is a key wherever it is kept as one: one read as the other
	kind would never be found. The legacy format keeps the class on the wire; here the
	cluster is taken to use one kind."

	^ gossiper localEndpoint address class withAll: aByteArray
]

{ #category : 'gossiping' }
GossipScuttlebuttProtocol >> beat [

	self table beat
]

{ #category : 'testing' }
GossipScuttlebuttProtocol >> canRemoveKeys [

	^ true
]

{ #category : 'accessing' }
GossipScuttlebuttProtocol >> checkValue: aValue ofKey: aKey [
	"Plain data, and small enough that a datagram of the budget can carry the entry: a member whose first entry a datagram can not take is left out of every datagram, so the entry is refused here, where its writer can see it."

	| size |
	(self isPlainValue: aValue) ifFalse: [
		self error: 'the value of ' , aKey printString , ' is a '
			, aValue class name
			, ', and this protocol carries plain data only: a String, an Integer, a Boolean, nil, an Array or a Dictionary of these' ].
	size := self sizeOfAckCarryingKey: aKey value: aValue.
	size > gossiper budget ifTrue: [
		^ GossipEntryTooLarge new
			  key: aKey;
			  size: size;
			  budget: gossiper budget;
			  signal ]
]

{ #category : 'gossiping' }
GossipScuttlebuttProtocol >> clearTombstones [

	^ self table clearTombstones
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
GossipScuttlebuttProtocol >> encode: aMessage [

	^ STON toString: aMessage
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

{ #category : 'decoding' }
GossipScuttlebuttProtocol >> expectedSizeOfKind: aString [
	"How many places a message of that kind has, head included; nil for a kind there is not."

	aString = 'syn' ifTrue: [ ^ 6 ].
	aString = 'ack' ifTrue: [ ^ 6 ].
	aString = 'ack2' ifTrue: [ ^ 5 ].
	^ nil
]

{ #category : 'encoding' }
GossipScuttlebuttProtocol >> headOfKind: aString [
	"The head of a message this image sends."

	^ {
		  self class formatVersion.
		  gossiper cluster.
		  aString.
		  (self wireEndpoint: gossiper localEndpoint) }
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

{ #category : 'reading members' }
GossipScuttlebuttProtocol >> knowsMember: aGossipEndpoint [

	table ifNil: [ ^ false ].
	^ (table
		   memberAt: (self wireEndpoint: aGossipEndpoint)
		   ifAbsent: [ nil ]) notNil
]

{ #category : 'reading members' }
GossipScuttlebuttProtocol >> lastSeenOfMember: aGossipEndpoint [

	^ self table lastSeenOf: (self wireEndpoint: aGossipEndpoint)
]

{ #category : 'accessing' }
GossipScuttlebuttProtocol >> localEndpointState [

	^ self error:
		  'this protocol keeps no GossipEndpointState; members are read through the readers of the gossiper'
]

{ #category : 'reading members' }
GossipScuttlebuttProtocol >> memberEndpoints [

	^ self table addresses collect: [ :each | self endpointFrom: each ]
]

{ #category : 'accessing' }
GossipScuttlebuttProtocol >> ownValueOfKey: aString [

	^ self table ownState
		  valueOfKey: aString
		  ifAbsent: [ KeyNotFound signal: 'state ' , aString printString , ' not found' ]
]

{ #category : 'decoding' }
GossipScuttlebuttProtocol >> process: aMessage from: anEndpoint [
	"A syn is answered, to where it names as its sender or, if it names none, to where
	it came from. An ack is learned from and answered with an ack2, and an ack2 is
	learned from."

	| kind |
	kind := aMessage at: 3.
	kind = 'syn' ifTrue: [ ^ self processSyn: aMessage from: anEndpoint ].
	kind = 'ack' ifTrue: [ ^ self processAck: aMessage ].
	kind = 'ack2' ifTrue: [ ^ self table applyDeltas: (aMessage at: 5) ].
	^ self error: 'unknown kind of message ' , kind printString
]

{ #category : 'decoding' }
GossipScuttlebuttProtocol >> processAck: anArray [

	| packer sender |
	self table applyDeltas: (anArray at: 6).
	sender := (anArray at: 4) ifNil: [ ^ self ].
	packer := GossipPacker
		          budget: gossiper budget
		          head: (self headOfKind: 'ack2')
		          parts: 1
		          tail: #(  ).
	self table packAnswerToAckDigests: (anArray at: 5) with: packer.
	gossiper sendMessage: packer message to: (self endpointFrom: sender)
]

{ #category : 'decoding' }
GossipScuttlebuttProtocol >> processSyn: anArray from: anEndpoint [

	| packer ack sender digests |
	digests := anArray at: 5.
	packer := GossipPacker
		          budget: gossiper budget
		          head: (self headOfKind: 'ack')
		          parts: 2
		          tail: #(  ).
	"An observer names no sender and holds no table of its own to name: what its syn does not mention is what it lacks, whatever the last place says."
	self table
		packAnswerToSynDigests: digests
		complete: ((anArray at: 4) isNil or: [ digests size = (anArray at: 6) ])
		with: packer.
	ack := packer message.
	sender := anArray at: 4.
	sender
		ifNil: [ gossiper reply: ack to: anEndpoint ]
		ifNotNil: [ gossiper sendMessage: ack to: (self endpointFrom: sender) ]
]

{ #category : 'decoding' }
GossipScuttlebuttProtocol >> receive: aString from: anEndpoint [

	| array size |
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
	size := self expectedSizeOfKind: (array at: 3).
	size ifNil: [
		^ self error: 'unknown kind of message ' , (array at: 3) printString ].
	array size = size ifFalse: [
		^ self error: 'a message of kind ' , (array at: 3) , ' of ' , array size printString , ' places' ].
	gossiper receivedMessage: array from: anEndpoint
]

{ #category : 'test support' }
GossipScuttlebuttProtocol >> recordMember: aGossipEndpoint values: aDictionary seenAt: aDateAndTimeOrNil [

	self table
		recordMember: (self wireEndpoint: aGossipEndpoint)
		values: aDictionary
		seenAt: aDateAndTimeOrNil
]

{ #category : 'decoding' }
GossipScuttlebuttProtocol >> rememberedSenderLimit [
	"How many senders are remembered as already said. Past it the memory starts
	over: a line said twice is better than a set that grows with whatever sends."

	^ 256
]

{ #category : 'gossiping' }
GossipScuttlebuttProtocol >> removeOwnKey: aString [
	"A tombstone at the next version, with the moment of this image's clock; nothing, and no version, for a key that is not there or is deleted already."

	self table ownState deleteKey: aString at: gossiper clock now
]

{ #category : 'gossiping' }
GossipScuttlebuttProtocol >> restart [

	table := nil
]

{ #category : 'accessing' }
GossipScuttlebuttProtocol >> sizeOfAckCarryingKey: aKey value: aValue [
	"The size of the smallest ack that can carry an entry of this image: the head, no digests and one node delta with only that entry. What is not known when the entry is written is taken as large as it can come to be, because the entry travels on in the ack of any member, which has an endpoint of its own, and the numbers grow: the endpoints are the widest there are, the heartbeat has ten digits, and the three versions of the delta have the width of the version of the entry. The generation is this image's."

	| member version delta |
	member := table ifNotNil: [ table memberAt: table ownAddress ifAbsent: [ nil ] ].
	version := member ifNil: [ 1 ] ifNotNil: [ member maxVersion + 1 ].
	delta := {
		         self class widestEndpointText.
		         gossiper generation.
		         self class widestHeartbeat.
		         version.
		         version.
		         version.
		         { { aKey. version. aValue } } }.
	^ GossipPacker sizeOf: {
			  self class formatVersion.
			  gossiper cluster.
			  'ack'.
			  self class widestEndpointText.
			  #(  ).
			  { delta } }
]

{ #category : 'gossiping' }
GossipScuttlebuttProtocol >> synMessageFrom: aSenderOrNil [
	"The digests of this image's own entry and of as many other members as the budget takes, drawn each time, and how many members are held, so that the other side can tell a syn that names all of them from one that does not."

	| packer |
	packer := GossipPacker
		          budget: gossiper budget
		          head: {
				          self class formatVersion.
				          gossiper cluster.
				          'syn'.
				          (aSenderOrNil ifNotNil: [ :each | self wireEndpoint: each ]) }
		          parts: 1
		          tail: { self table numberOfMembers }.
	self table packDigestsWith: packer part: 1.
	^ packer message
]

{ #category : 'accessing' }
GossipScuttlebuttProtocol >> table [
	"What this protocol keeps of the members: the model of its own."

	^ table ifNil: [ table := GossipMemberTable for: gossiper ]
]

{ #category : 'encoding' }
GossipScuttlebuttProtocol >> trafficKindOf: aMessage [

	^ (aMessage at: 3) asSymbol
]

{ #category : 'reading members' }
GossipScuttlebuttProtocol >> valueOfKey: aString atMember: aGossipEndpoint ifAbsent: aBlock [

	^ (self table
		   memberAt: (self wireEndpoint: aGossipEndpoint)
		   ifAbsent: [ ^ aBlock value ])
		  valueOfKey: aString
		  ifAbsent: aBlock
]

{ #category : 'reading members' }
GossipScuttlebuttProtocol >> valuesWithKeyPrefix: aString atMember: aGossipEndpoint [

	| values |
	values := Dictionary new.
	(self table
		 memberAt: (self wireEndpoint: aGossipEndpoint)
		 ifAbsent: [ ^ values ]) keysAndValuesDo: [ :key :value |
		(key beginsWith: aString) ifTrue: [ values at: key put: value ] ].
	^ values
]

{ #category : 'test support' }
GossipScuttlebuttProtocol >> versionOfKey: aString atMember: aGossipEndpoint [

	^ (self table
		   memberAt: (self wireEndpoint: aGossipEndpoint)
		   ifAbsent: [ ^ nil ]) versionOfKey: aString
]

{ #category : 'encoding' }
GossipScuttlebuttProtocol >> wireEndpoint: anEndpoint [

	^ anEndpoint printString
]

{ #category : 'gossiping' }
GossipScuttlebuttProtocol >> writeOwnKey: aString value: anObject [

	self table ownState setKey: aString value: anObject
]
