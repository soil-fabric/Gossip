"
What a gossiper holds of the cluster in the scuttlebutt protocol, and the comparison that keeps it level with the others: one GossipMemberState for each member it has heard of, keyed by the address as a String, its own entry among them once it has touched it.

Everything that goes in and out is plain data, the digests and the node deltas of the format (GossipScuttlebuttProtocol), and no object of this package is in it. The table answers the digests of a syn or an ack with what the sender lacks and what this one lacks, and applies the deltas of an ack or an ack2.

How a digest is read ([ address, generation, heartbeat, maxVersion, lastGcVersion ]), for the member the digest is about:
 - the member is this one: the other side is told what it lacks as for any member, and nothing is taken over from it; the state of a member is written by that member alone;
 - the other side has a lower generation, or does not know the member: a delta from the start, which replaces what it has;
 - the other side has a higher generation, or this one does not know the member: it is asked for, by an own digest in the answer (a member not known counts as generation 0);
 - the same generation: a higher heartbeat is taken over and stamps the member as seen, and then the versions decide: a delta of what is above the other side's, a request if the other side is ahead, nothing if they are level.
The heartbeat decides nothing about deltas. A cluster at rest, where the heartbeats move and the versions do not, answers every digest with nothing.

How a delta is applied: a lower generation than held is out of date and dropped; a higher one, or the first one, starts a copy of its own; then the heartbeat as for a digest; a delta whose range begins above what is held is dropped, because a piece before it is missing; and what is above the held version is written in order, the highest version of the copy following the delta and never going down. The tombstones and the budget of a datagram come with the steps that follow; the lastGcVersion is carried and always 0 until then.

A member that a syn does not mention is one the sender does not know, and gets a delta from the start. That holds while a syn names everything the sender knows.

The clock and the log are the gossiper's.
"
Class {
	#name : 'GossipMemberTable',
	#superclass : 'Object',
	#instVars : [
		'gossiper',
		'members'
	],
	#category : 'Gossip',
	#package : 'Gossip'
}

{ #category : 'instance creation' }
GossipMemberTable class >> for: aGossiper [

	^ self new
		  gossiper: aGossiper;
		  yourself
]

{ #category : 'reading' }
GossipMemberTable >> addresses [

	^ members keys
]

{ #category : 'answering' }
GossipMemberTable >> answerAckDigests: aCollection [
	"What the sender of an ack still lacks, as deltas. What this one lacks it asks for in the next round: an ack2 carries no digests."

	| deltas |
	deltas := OrderedCollection new.
	aCollection do: [ :each |
		self compare: each requests: nil deltas: deltas ].
	^ deltas asArray
]

{ #category : 'answering' }
GossipMemberTable >> answerSynDigests: aCollection [
	"What the answer to a syn holds: the digests of what this one lacks or is behind in, and the deltas of what the sender lacks, as an array of the two."

	| requests deltas mentioned |
	requests := OrderedCollection new.
	deltas := OrderedCollection new.
	mentioned := Set new.
	aCollection do: [ :each |
		mentioned add: (each at: 1).
		self compare: each requests: requests deltas: deltas ].
	members keysAndValuesDo: [ :address :member |
		(mentioned includes: address) ifFalse: [
			deltas add: (member deltaAfter: 0) ] ].
	^ { requests asArray. deltas asArray }
]

{ #category : 'applying' }
GossipMemberTable >> applyDelta: aDelta [
	"One node delta, in the order of the rules above."

	| address generation member before isNew moved |
	address := aDelta at: 1.
	address = self ownAddress ifTrue: [ ^ self ].
	generation := aDelta at: 2.
	member := members at: address ifAbsent: [ nil ].
	(member notNil and: [ generation < member generation ]) ifTrue: [ ^ self ].
	before := self valuesOf: member.
	isNew := member isNil or: [ generation > member generation ].
	isNew ifTrue: [
		self logIncarnationOf: address from: member to: generation.
		member := members
			          at: address
			          put:
				          (GossipMemberState address: address generation: generation) ].
	moved := member catchHeartbeatUpTo: (aDelta at: 3).
	"A new incarnation counts as movement: its counter starts over, so it says
	nothing, but the member itself is demonstrably there."
	(moved or: [ isNew ]) ifTrue: [ member seenAt: self clock now ].
	self applyEntriesOf: aDelta to: member against: before
]

{ #category : 'applying' }
GossipMemberTable >> applyDeltas: aCollection [

	aCollection do: [ :each | self applyDelta: each ]
]

{ #category : 'applying' }
GossipMemberTable >> applyEntriesOf: aDelta to: aMember against: oldValues [
	"The part of a delta that is about the keys: dropped if a piece before it is missing, started over if the member has cleared what this copy holds, and otherwise everything above the version held."

	| from |
	from := aDelta at: 4.
	from > aMember maxVersion ifTrue: [ ^ self ].
	(from = 0 and: [ aMember maxVersion < (aDelta at: 6) ]) ifTrue: [
		aMember discardEntries ].
	(aDelta at: 7)
		select: [ :each | (each at: 2) > aMember maxVersion ]
		thenDo: [ :each |
			self
				logChangeOf: aMember address
				key: (each at: 1)
				value: (each at: 3)
				against: oldValues.
			aMember
				setKey: (each at: 1)
				value: (each at: 3)
				version: (each at: 2) ].
	aMember raiseMaxVersionTo: (aDelta at: 5).
	aMember raiseLastGcVersionTo: (aDelta at: 6)
]

{ #category : 'accessing' }
GossipMemberTable >> beat [
	"This image speaks: its own heartbeat moves, and it is seen at this moment like any member that is heard from, its own entry included."

	self ownState beat.
	self ownState seenAt: self clock now
]

{ #category : 'private' }
GossipMemberTable >> clock [

	^ gossiper clock
]

{ #category : 'answering' }
GossipMemberTable >> compare: aDigest requests: requests deltas: deltas [
	"One digest of the other side against this one's copy, by the rules above. Requests may be nil, where there is no way to make one. About this image itself the other side is told what it lacks like about any member, and nothing is taken over or asked for: the state of a member is written by that member alone."

	| address member generation version isOwn |
	address := aDigest at: 1.
	isOwn := address = self ownAddress.
	member := members at: address ifAbsent: [
		          ^ isOwn ifFalse: [
			            self requestUnknown: address into: requests ] ].
	generation := aDigest at: 2.
	generation > member generation ifTrue: [
		^ isOwn ifFalse: [ self request: member into: requests ] ].
	generation < member generation ifTrue: [
		^ deltas add: (member deltaAfter: 0) ].
	isOwn ifFalse: [
		(member catchHeartbeatUpTo: (aDigest at: 3)) ifTrue: [
			member seenAt: self clock now ] ].
	version := aDigest at: 4.
	version < member lastGcVersion ifTrue: [
		^ deltas add: (member deltaAfter: 0) ].
	version < member maxVersion ifTrue: [
		^ deltas add: (member deltaAfter: version) ].
	(version > member maxVersion and: [ isOwn not ]) ifTrue: [
		self request: member into: requests ]
]

{ #category : 'accessing' }
GossipMemberTable >> digests [
	"The digest of every member held, this image's own included."

	^ (members values collect: #digest) asArray
]

{ #category : 'accessing' }
GossipMemberTable >> gossiper: aGossiper [

	gossiper := aGossiper
]

{ #category : 'initialization' }
GossipMemberTable >> initialize [

	super initialize.
	members := Dictionary new
]

{ #category : 'reading' }
GossipMemberTable >> lastSeenOf: anAddress [
	"When that member's heartbeat was last seen to move, nil if never or if the member is not known."

	^ (members at: anAddress ifAbsent: [ ^ nil ]) lastSeen
]

{ #category : 'logging' }
GossipMemberTable >> log: aString [

	gossiper log: aString
]

{ #category : 'logging' }
GossipMemberTable >> logChangeOf: anAddress key: aKey value: aValue against: oldValues [
	"A line for a key that is new here or has another value, and none for what is only said again - at rest the cluster says nothing."

	(oldValues includesKey: aKey)
		ifFalse: [
			self log: anAddress , ' announces ' , aKey asString , ' = '
				, (self said: aValue against: nil) ]
		ifTrue: [
			(oldValues at: aKey) = aValue ifFalse: [
				self log: anAddress , ' changes ' , aKey asString , ' '
					, (self said: aValue against: (oldValues at: aKey)) ] ]
]

{ #category : 'logging' }
GossipMemberTable >> logIncarnationOf: anAddress from: aMemberOrNil to: aGeneration [
	"A member nobody here had heard of, and one that is back as another incarnation of itself; the second is the one worth seeing on a deploy."

	aMemberOrNil
		ifNil: [
			self log: 'new endpoint ' , anAddress , ', generation '
				, aGeneration printString ]
		ifNotNil: [
			self log: anAddress , ' restarted, generation '
				, aMemberOrNil generation printString , ' -> '
				, aGeneration printString ]
]

{ #category : 'reading' }
GossipMemberTable >> memberAt: anAddress ifAbsent: aBlock [

	^ members at: anAddress ifAbsent: aBlock
]

{ #category : 'accessing' }
GossipMemberTable >> ownAddress [

	^ gossiper localEndpoint printString
]

{ #category : 'accessing' }
GossipMemberTable >> ownState [
	"This image's own entry, made when it is first asked for: it is a member from the moment it touches its own state, and not before - an observer never does."

	^ members at: self ownAddress ifAbsentPut: [
		  self log:
			  'this incarnation is generation ' , gossiper generation printString.
		  GossipMemberState
			  address: self ownAddress
			  generation: gossiper generation ]
]

{ #category : 'test support' }
GossipMemberTable >> recordMember: anAddress values: aDictionary seenAt: aDateAndTimeOrNil [
	"What a datagram would have left behind, without it: the member with these keys written to it and, unless nil, that moment as when it was seen. A member not known is made, in generation 0, which any generation a datagram brings replaces."

	| member |
	member := anAddress = self ownAddress
		          ifTrue: [ self ownState ]
		          ifFalse: [
			          members at: anAddress ifAbsentPut: [
				          GossipMemberState address: anAddress generation: 0 ] ].
	aDictionary keysAndValuesDo: [ :key :value |
		member setKey: key value: value ].
	aDateAndTimeOrNil ifNotNil: [ member seenAt: aDateAndTimeOrNil ]
]

{ #category : 'answering' }
GossipMemberTable >> request: aMember into: aCollectionOrNil [
	"Ask for what the other side has above what is held: the digest as it stands here."

	aCollectionOrNil ifNotNil: [ :requests | requests add: aMember digest ]
]

{ #category : 'answering' }
GossipMemberTable >> requestUnknown: anAddress into: aCollectionOrNil [
	"Ask for a member from the start: it is not known here, which is generation 0 and nothing held."

	aCollectionOrNil ifNotNil: [ :requests |
		requests add: { anAddress. 0. 0. 0. 0 } ]
]

{ #category : 'logging' }
GossipMemberTable >> said: aValue against: anOldValueOrNil [
	"How a value is put in a line: a scalar outright, a list as the difference. The words are those of the other model's log, and its code says them."

	^ GossipEndpoints new said: aValue against: anOldValueOrNil
]

{ #category : 'accessing' }
GossipMemberTable >> valuesOf: aMemberOrNil [
	"The values a member holds, key to value, taken before a delta is applied so that the two can be compared."

	| values |
	values := Dictionary new.
	aMemberOrNil ifNotNil: [
		aMemberOrNil keysAndValuesDo: [ :key :value | values at: key put: value ] ].
	^ values
]
