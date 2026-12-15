"
What a gossiper holds of the cluster in the scuttlebutt protocol, and the comparison that keeps it level with the others: one GossipMemberState for each member it has heard of, keyed by the address as a String, its own entry among them once it has touched it.

Everything that goes in and out is plain data, the digests and the node deltas of the format (GossipScuttlebuttProtocol), and no object of this package is in it. The table answers the digests of a syn or an ack with what the sender lacks and what this one lacks, and applies the deltas of an ack or an ack2.

How a digest is read ([ address, generation, heartbeat, maxVersion, lastGcVersion ]), for the member the digest is about:
 - the member is this one: the other side is told what it lacks as for any member, and nothing is taken over from it; the state of a member is written by that member alone;
 - the other side has a lower generation, or does not know the member: a delta from the start, which replaces what it has;
 - the other side has a higher generation, or this one does not know the member: it is asked for, by an own digest in the answer (a member not known counts as generation 0);
 - the same generation: a higher heartbeat is taken over and stamps the member as seen, and then the versions decide: if the maxVersion and the lastGcVersion of the other side are both below this one's lastGcVersion, a delta from the start (the other side has missed deletions that are cleared away here; one that already has the mark, as after the first piece of a delta that was cut, is not started over again); otherwise a delta of what is above the other side's maxVersion, a request if the other side is ahead, nothing if they are level.
The heartbeat decides nothing about deltas. A cluster at rest, where the heartbeats move and the versions do not, answers every digest with nothing.

How a delta is applied: a lower generation than held is out of date and dropped; a higher one, or the first one, starts a copy of its own; then the heartbeat as for a digest; a delta whose range begins above what is held is dropped, because a piece before it is missing; and what is above the held version is written in order, the highest version of the copy following the delta and never going down. A copy is started over by a delta only if it begins at 0 and has a lastGcVersion above the copy's own lastGcVersion and above its maxVersion; the mark is taken over with it. An entry of two places, [ key, version ], is a deletion: the key goes from the copy, and a tombstone is kept, stamped with this image's clock, unless its version is not above the copy's lastGcVersion. Every round (#beat) each member of the table, the copies as well as this one, clears away the tombstones older than the grace period of the gossiper (Gossiper>>tombstoneGracePeriod), and its lastGcVersion rises to the highest version cleared; the maxVersion stays. Each image does this by its own clock, so for a while the digests differ in the lastGcVersion alone, which says nothing: only a maxVersion below the other's mark does.

The budget of a datagram (Gossiper>>budget) is kept by packing the answers (#packAnswerToSynDigests:complete:with:, #packAnswerToAckDigests:with:) into a GossipPacker. The deltas are packed in the order of what the other side lacks: the members it does not know first, then the one with most entries missing, a draw among the ones that are alike (Gossiper>>random). A delta that does not fit whole is cut after its last entry that does, and its maxVersion is the version of that entry; if not even the first entry fits, the member is left out and the next is tried. What was left out is asked for again in the next round. The requests of an answer to a syn come first but take at most half of the budget as long as deltas are owed.

A syn names as many of the members its sender holds as the budget takes, its own first and the others drawn each time, and says in its last place how many it holds. A syn that names that many is complete, and a member that it does not mention is one the sender does not know, and gets a delta from the start. A syn that names fewer is incomplete, and what it does not mention may be known to the sender or not: nothing is sent for it, or every round would start every member that was not drawn over. A digest in it for a member that is not known here is asked for, as in any syn; that is how a sender with a table larger than a syn learns the members it does not have, from the syns of the others. The syn of an observer, which names no sender, is taken as complete whatever its last place says (GossipScuttlebuttProtocol>>processSyn:from:): an observer is in nobody's table and hears no syns, so nobody else would tell it of the members its syn leaves out, and they are sent from the start, packed over several rounds. What its syn leaves out and it already knows is sent again, in the draw among the members it is taken not to know.

The clock and the log are the gossiper's.
"
Class {
	#name : 'GossipMemberTable',
	#superclass : 'Object',
	#instVars : [
		'gossiper',
		'members',
		'ownEndpoint',
		'ownAddressText'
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
	"What the sender of an ack still lacks, all of it, as deltas, with no regard to the size of a datagram (that is #packAnswerToAckDigests:with:). What this one lacks it asks for in the next round: an ack2 carries no digests."

	^ ((self owedByAckDigests: aCollection) collect: [ :each |
		   each first deltaAfter: each second ]) asArray
]

{ #category : 'answering' }
GossipMemberTable >> answerSynDigests: aCollection [
	"As #answerSynDigests:complete: for a syn that names everything its sender holds."

	^ self answerSynDigests: aCollection complete: true
]

{ #category : 'answering' }
GossipMemberTable >> answerSynDigests: aCollection complete: aBoolean [
	"What the answer to a syn holds if nothing were left out: the digests of what this one lacks or is behind in, and the deltas of what the sender lacks, as an array of the two. What goes in a datagram is #packAnswerToSynDigests:complete:with:."

	| requests owed |
	requests := OrderedCollection new.
	owed := self
		        owedBySynDigests: aCollection
		        complete: aBoolean
		        requests: requests.
	^ {
		  requests asArray.
		  (owed collect: [ :each | each first deltaAfter: each second ])
			  asArray }
]

{ #category : 'applying' }
GossipMemberTable >> applyDeletion: anEntry to: aMember [
	"An entry of two places: the key was deleted at that version. A line is logged only for a key that this copy had, as the line of a key it never heard of would say nothing."

	(aMember
		 removeKey: (anEntry at: 1)
		 version: (anEntry at: 2)
		 at: self clock now) ifTrue: [
		self log: aMember address , ' takes back ' , (anEntry at: 1) asString ]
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
	"The part of a delta that is about the keys: dropped if a piece before it is missing, and otherwise everything above the version held. A delta that carries a lastGcVersion above what this copy has and above its maxVersion says that the member has cleared away what this copy may still hold: it starts the copy over if it begins at 0, and is dropped if it does not, since the piece before it is missing. A copy that has already taken over the mark, as it does with the first piece of a delta that was cut, is not started over by the pieces after it. A lastGcVersion above what this copy has but not above its maxVersion is no reason to start over: everything up to it was seen here."

	| from lastGc |
	from := aDelta at: 4.
	lastGc := aDelta at: 6.
	from > aMember maxVersion ifTrue: [ ^ self ].
	(lastGc > aMember lastGcVersion and: [ lastGc > aMember maxVersion ])
		ifTrue: [
			from = 0 ifFalse: [ ^ self ].
			aMember discardEntries ].
	(aDelta at: 7)
		select: [ :each | (each at: 2) > aMember maxVersion ]
		thenDo: [ :each |
			each size = 2
				ifTrue: [ self applyDeletion: each to: aMember ]
				ifFalse: [
					self
						logChangeOf: aMember address
						key: (each at: 1)
						value: (each at: 3)
						against: oldValues.
					aMember
						setKey: (each at: 1)
						value: (each at: 3)
						version: (each at: 2) ] ].
	aMember raiseMaxVersionTo: (aDelta at: 5).
	aMember raiseLastGcVersionTo: (aDelta at: 6)
]

{ #category : 'accessing' }
GossipMemberTable >> beat [
	"This image speaks: its own heartbeat moves, and it is seen at this moment like any member that is heard from, its own entry included."

	self ownState beat.
	self ownState seenAt: self clock now.
	self clearTombstones
]

{ #category : 'clearing' }
GossipMemberTable >> clearTombstones [
	"Every member held, this image's own and the copies, loses the tombstones that are older than the grace period, by this image's clock; the lastGcVersion of that member rises to the highest cleared. Answers how many were cleared."

	| limit cleared |
	limit := self clock now - gossiper tombstoneGracePeriod.
	cleared := 0.
	members valuesDo: [ :each |
		cleared := cleared + (each clearTombstonesOlderThan: limit) ].
	^ cleared
]

{ #category : 'private' }
GossipMemberTable >> clock [

	^ gossiper clock
]

{ #category : 'answering' }
GossipMemberTable >> compare: aDigest requests: requests owed: owed [
	"One digest of the other side against this one's copy, by the rules above. Requests may be nil, where there is no way to make one. What the other side lacks is added to owed, as an array of the member, the version the delta is to start above and whether the other side does not know the member at all. About this image itself the other side is told what it lacks like about any member, and nothing is taken over or asked for: the state of a member is written by that member alone."

	| address member generation version isOwn |
	address := aDigest at: 1.
	isOwn := address = self ownAddress.
	member := members at: address ifAbsent: [
		          ^ isOwn ifFalse: [
			            self requestUnknown: address into: requests ] ].
	generation := aDigest at: 2.
	generation > member generation ifTrue: [
		^ isOwn ifFalse: [ self request: member into: requests ] ].
	generation < member generation ifTrue: [ ^ owed add: { member. 0. true } ].
	isOwn ifFalse: [
		(member catchHeartbeatUpTo: (aDigest at: 3)) ifTrue: [
			member seenAt: self clock now ] ].
	version := aDigest at: 4.
	(version < member lastGcVersion and: [
		 (aDigest at: 5) < member lastGcVersion ]) ifTrue: [
		^ owed add: { member. 0. false } ].
	version < member maxVersion ifTrue: [
		^ owed add: { member. version. false } ].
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
GossipMemberTable >> numberOfMembers [
	"How many members are held, this image's own among them once it has touched its state."

	^ members size
]

{ #category : 'answering' }
GossipMemberTable >> owedByAckDigests: aCollection [

	| owed |
	owed := OrderedCollection new.
	aCollection do: [ :each |
		self compare: each requests: nil owed: owed ].
	^ owed
]

{ #category : 'answering' }
GossipMemberTable >> owedBySynDigests: aCollection complete: aBoolean requests: requests [
	"What the sender of a syn lacks, and into requests what this one lacks of it. A member that the syn does not mention is one the sender does not know only if the syn is complete, that is, names everything its sender holds; of a syn that names some of it nothing follows for the others, and they are left alone."

	| owed mentioned |
	owed := OrderedCollection new.
	mentioned := Set new.
	aCollection do: [ :each |
		mentioned add: (each at: 1).
		self compare: each requests: requests owed: owed ].
	aBoolean ifTrue: [
		members keysAndValuesDo: [ :address :member |
			(mentioned includes: address) ifFalse: [
				owed add: { member. 0. true } ] ] ].
	^ owed
]

{ #category : 'answering' }
GossipMemberTable >> owedItem: anItem comesBefore: anotherItem [
	"The order the deltas are packed in. An item is an owed (the member, the version to start above, whether the other side does not know the member), the number of entries the other side lacks of it and a number drawn for it: the members the other side does not know come first, then the one with most missing, and among the ones that are alike the draw decides."

	| unknown otherUnknown |
	unknown := anItem first third.
	otherUnknown := anotherItem first third.
	unknown = otherUnknown ifFalse: [ ^ unknown ].
	anItem second = anotherItem second ifFalse: [
		^ anItem second > anotherItem second ].
	^ anItem third <= anotherItem third
]

{ #category : 'accessing' }
GossipMemberTable >> ownAddress [
	"The text of the endpoint of this image, printed again only when the endpoint is not the one printed last: it is asked for once for every digest of every syn."

	| endpoint |
	endpoint := gossiper localEndpoint.
	(ownEndpoint notNil and: [ ownEndpoint = endpoint ]) ifFalse: [
		ownEndpoint := endpoint.
		ownAddressText := endpoint printString ].
	^ ownAddressText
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

{ #category : 'answering' }
GossipMemberTable >> packAnswerToAckDigests: aCollection with: aPacker [
	"What the sender of an ack lacks, as far as the datagram takes it: the first part of the packer is the deltas."

	self
		packOwed: (self owedByAckDigests: aCollection)
		with: aPacker
		part: 1
]

{ #category : 'answering' }
GossipMemberTable >> packAnswerToSynDigests: aCollection complete: aBoolean with: aPacker [
	"The answer to a syn as far as the datagram takes it: the requests in the first part of the packer and the deltas in the second. The requests are small and come first, but while there are deltas to send they take no more than half the budget; one that is left out is made again in the next round."

	| requests owed |
	requests := OrderedCollection new.
	owed := self
		        owedBySynDigests: aCollection
		        complete: aBoolean
		        requests: requests.
	self
		packRequests: requests
		with: aPacker
		part: 1
		limit: (owed isEmpty
				 ifTrue: [ aPacker budget ]
				 ifFalse: [ aPacker budget // 2 ]).
	self packOwed: owed with: aPacker part: 2
]

{ #category : 'answering' }
GossipMemberTable >> packDigestsWith: aPacker part: anIndex [
	"The digests of a syn: this image's own first, so that it is always known to whoever is spoken to, and then as many of the others as fit, in an order drawn each time. What does not fit is what the syn leaves out, and it is said to be incomplete by the number of members it names beside the number held."

	| own others |
	own := members at: self ownAddress ifAbsent: [ nil ].
	own ifNotNil: [ aPacker add: own digest to: anIndex ].
	others := members values reject: [ :each | each == own ].
	(others shuffledBy: gossiper random) do: [ :each |
		aPacker add: each digest to: anIndex ]
]

{ #category : 'answering' }
GossipMemberTable >> packOwed: owed with: aPacker part: anIndex [
	"The deltas that are owed, in the order of #owedItem:comesBefore:, each as much of it as the datagram takes. One of which not even the first entry fits is left out, and the next is tried."

	| ordered |
	ordered := (owed collect: [ :each |
		            {
			            each.
			            (each first numberOfEntriesAfter: each second).
			            gossiper random next } ]) sorted: [ :a :b |
		           self owedItem: a comesBefore: b ].
	ordered do: [ :each |
		aPacker
			addDeltaOf: each first first
			after: each first second
			to: anIndex ]
]

{ #category : 'answering' }
GossipMemberTable >> packRequests: aCollection with: aPacker part: anIndex limit: aSize [
	"In an order drawn each time, so that the requests that do not fit are not always the same."

	(aCollection asArray shuffledBy: gossiper random) do: [ :each |
		aPacker add: each to: anIndex limit: aSize ]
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
	"How a value is put in a line: a scalar outright, a list as the difference. The words are those of GossipChangeWording, the same as the other model's log says them."

	^ GossipChangeWording new said: aValue against: anOldValueOrNil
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
