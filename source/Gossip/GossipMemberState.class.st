"
What one gossiper holds of one member of the cluster, in the model of the scuttlebutt protocol: the incarnation (generation), the heartbeat as a counter of its own, the keys with their value and version, and the highest version there is.

The heartbeat and the versions of the keys are two counters. A key is written with the next version, and the highest version is where the keys of this member stand; the heartbeat moves whenever the member speaks and says nothing about its keys. That is what lets a cluster at rest exchange digests and nothing else: the heartbeats differ every round, the keys do not.

For the member that this is the source of every number; for a copy of another member it is the mirror of what that one told, and it moves along with what arrives. It goes back only when the copy is started over, by a delta that begins at 0 and carries a mark above what the copy has (#discardEntries): a delta that was cut leaves the copy for a while behind where it stood, which is right, and the next rounds bring it up again. When this member last was seen is local knowledge and never travels. Addresses are Strings, 'a.b.c.d:port', which is what the table of members is keyed by: one kind of key whatever kind of address a gossiper has.

A key that was deleted leaves a tombstone beside the entries: the version the deletion has and the moment this image learned of it, by its own clock, which never travels. The readers do not see a tombstone, so a deleted key is one that is not there; nil is a value like any other. What the others are sent is the entries and the tombstones together in the order of their version (#entriesAfter:), a tombstone as [ key, version ] and an entry as [ key, version, value ]. A tombstone is kept until a grace period has gone by, and then cleared away (#clearTombstonesOlderThan:), which raises the lastGcVersion to the highest version cleared: whoever stands behind that mark has missed deletions that are not there to be told any more and is started over. Setting a key takes its tombstone away, and deleting takes the entry.

The keys are held as arrays of version and value, so that nothing here is an object another image would have to know the class of. A value is held as a tree of its own (GossipMemberState class>>treeCopyOf:), whatever the caller or the datagram did with the objects in it.
"
Class {
	#name : 'GossipMemberState',
	#superclass : 'Object',
	#instVars : [
		'address',
		'generation',
		'heartbeat',
		'maxVersion',
		'lastGcVersion',
		'entries',
		'tombstones',
		'lastSeen'
	],
	#category : 'Gossip',
	#package : 'Gossip'
}

{ #category : 'instance creation' }
GossipMemberState class >> address: aString generation: anInteger [

	^ self new
		  address: aString;
		  generation: anInteger;
		  yourself
]

{ #category : 'copying' }
GossipMemberState class >> treeCopyOf: aValue [
	"The value with every Array and Dictionary in it made anew. STON writes an Array or a Dictionary that is twice in what it writes the second time as a reference to the first, which is shorter than the text of an Array and not a function of it alone; a value that is a tree, with no object in it twice and none that another value has, has the text its parts have (GossipPacker). What is no Array and no Dictionary is not written as a reference and stays."

	aValue class == Array ifTrue: [
		^ aValue collect: [ :each | self treeCopyOf: each ] ].
	aValue class == Dictionary ifTrue: [
		| copy |
		copy := Dictionary new.
		aValue keysAndValuesDo: [ :key :value |
			copy at: (self treeCopyOf: key) put: (self treeCopyOf: value) ].
		^ copy ].
	^ aValue
]

{ #category : 'accessing' }
GossipMemberState >> address [

	^ address
]

{ #category : 'accessing' }
GossipMemberState >> address: aString [

	address := aString
]

{ #category : 'beating' }
GossipMemberState >> beat [
	"The member's own heartbeat moves on by one. Only the member itself does this."

	^ heartbeat := heartbeat + 1
]

{ #category : 'beating' }
GossipMemberState >> catchHeartbeatUpTo: anInteger [
	"What this copy has been told of the member's heartbeat. True if that moved it, which is the one thing that says the member itself is there; never lowers it, since datagrams arrive out of order."

	anInteger > heartbeat ifFalse: [ ^ false ].
	heartbeat := anInteger.
	^ true
]

{ #category : 'clearing' }
GossipMemberState >> clearTombstonesOlderThan: aDateAndTime [
	"The tombstones that this image learned of before that moment are cleared away, and so is every tombstone below the highest version among them, so that what is left stands above the mark. The lastGcVersion is raised to that version; the maxVersion stays, it is a counter and does not hang on what is held. Answers how many were cleared."

	| highest cleared |
	highest := 0.
	tombstones valuesDo: [ :each |
		each second < aDateAndTime ifTrue: [ highest := highest max: each first ] ].
	highest = 0 ifTrue: [ ^ 0 ].
	cleared := tombstones size.
	tombstones := tombstones reject: [ :each | each first <= highest ].
	self raiseLastGcVersionTo: highest.
	^ cleared - tombstones size
]

{ #category : 'writing' }
GossipMemberState >> deleteKey: aString at: aDateAndTime [
	"A deletion at the source: the key goes, and a tombstone stands at the next version with this moment. Answers that version, or nil if the key is not there - nothing is deleted then, and no version is counted for it."

	| version |
	(entries includesKey: aString) ifFalse: [ ^ nil ].
	version := maxVersion + 1.
	maxVersion := version.
	entries removeKey: aString.
	tombstones at: aString put: { version. aDateAndTime }.
	^ version
]

{ #category : 'reading' }
GossipMemberState >> deltaAfter: aVersion [
	"What a reader who stands at aVersion lacks of this member, as plain data:

	    [ address, generation, heartbeat, fromVersionExcluded, maxVersion, lastGcVersion, entries ]

	with the entries above that version in ascending order, each as [ key, version, value ]. All of them are there: a delta that would not fit a datagram is cut by whoever builds the datagram, not here. The heartbeat is the member's current one, to be read by the receiver like that of a digest; it is never a reason to send a delta."

	^ {
		  address.
		  generation.
		  heartbeat.
		  aVersion.
		  maxVersion.
		  lastGcVersion.
		  (self entriesAfter: aVersion) }
]

{ #category : 'reading' }
GossipMemberState >> digest [
	"What this image says it holds of the member, as plain data:

	    [ address, generation, heartbeat, maxVersion, lastGcVersion ]"

	^ { address. generation. heartbeat. maxVersion. lastGcVersion }
]

{ #category : 'applying' }
GossipMemberState >> discardEntries [
	"A copy that has to start over: what the member has cleared away is gone from it, and so is what this copy held of that."

	entries := Dictionary new.
	tombstones := Dictionary new.
	maxVersion := 0
]

{ #category : 'reading' }
GossipMemberState >> entriesAfter: aVersion [
	"The entries and the tombstones above that version in the order of their version: [ key, version, value ] for what is set and [ key, version ] for what was deleted."

	| found |
	found := OrderedCollection new.
	entries keysAndValuesDo: [ :key :each |
		each first > aVersion ifTrue: [
			found add: {
					key.
					each first.
					each second } ] ].
	tombstones keysAndValuesDo: [ :key :each |
		each first > aVersion ifTrue: [
			found add: {
					key.
					each first } ] ].
	^ (found sorted: [ :x :y | (x at: 2) <= (y at: 2) ]) asArray
]

{ #category : 'accessing' }
GossipMemberState >> generation [

	^ generation
]

{ #category : 'accessing' }
GossipMemberState >> generation: anInteger [

	generation := anInteger
]

{ #category : 'reading' }
GossipMemberState >> hasTombstoneFor: aString [

	^ tombstones includesKey: aString
]

{ #category : 'accessing' }
GossipMemberState >> heartbeat [

	^ heartbeat
]

{ #category : 'initialization' }
GossipMemberState >> initialize [

	super initialize.
	generation := 0.
	heartbeat := 0.
	maxVersion := 0.
	lastGcVersion := 0.
	entries := Dictionary new.
	tombstones := Dictionary new
]

{ #category : 'reading' }
GossipMemberState >> keysAndValuesDo: aBlock [

	entries keysAndValuesDo: [ :key :each | aBlock value: key value: each second ]
]

{ #category : 'accessing' }
GossipMemberState >> lastGcVersion [

	^ lastGcVersion
]

{ #category : 'accessing' }
GossipMemberState >> lastSeen [
	"When this image last saw the heartbeat of the member move, by its own clock, or nil if never."

	^ lastSeen
]

{ #category : 'accessing' }
GossipMemberState >> maxVersion [

	^ maxVersion
]

{ #category : 'reading' }
GossipMemberState >> numberOfEntriesAfter: aVersion [
	"How many entries a reader who stands at that version lacks, the tombstones among them: what is behind is behind."

	^ (entries count: [ :each | each first > aVersion ])
	  + (tombstones count: [ :each | each first > aVersion ])
]

{ #category : 'reading' }
GossipMemberState >> numberOfTombstones [

	^ tombstones size
]

{ #category : 'printing' }
GossipMemberState >> printOn: aStream [

	aStream
		<< 'member ' << address printString
		<< ', generation ' << generation printString
		<< ', heartbeat ' << heartbeat printString
		<< ', maxVersion ' << maxVersion printString
]

{ #category : 'applying' }
GossipMemberState >> raiseLastGcVersionTo: anInteger [

	lastGcVersion := lastGcVersion max: anInteger
]

{ #category : 'applying' }
GossipMemberState >> raiseMaxVersionTo: anInteger [
	"The mirror of the member's counter, which it never leaves: a copy whose counter stands still tells the next asker that there is nothing newer, and what it lacks is never asked for."

	maxVersion := maxVersion max: anInteger
]

{ #category : 'applying' }
GossipMemberState >> removeKey: aString version: aVersion at: aDateAndTime [
	"What arrived: the key was deleted at that version. The entry goes, if there is one, and a tombstone is kept, stamped with this moment, unless the version is not above the mark: whoever sent it had not yet cleared it away, and here it would be one that is never cleared. Answers whether the key was held."

	| held |
	held := entries includesKey: aString.
	entries removeKey: aString ifAbsent: [  ].
	aVersion > lastGcVersion
		ifTrue: [ tombstones at: aString put: { aVersion. aDateAndTime } ]
		ifFalse: [ tombstones removeKey: aString ifAbsent: [  ] ].
	^ held
]

{ #category : 'accessing' }
GossipMemberState >> seenAt: aDateAndTimeOrNil [

	lastSeen := aDateAndTimeOrNil
]

{ #category : 'writing' }
GossipMemberState >> setKey: aString value: anObject [
	"A write at the source: the key stands at the next version, whether or not the value is the one it had. Answers that version."

	| version |
	version := maxVersion + 1.
	maxVersion := version.
	tombstones removeKey: aString ifAbsent: [  ].
	entries at: aString put: { version. (self class treeCopyOf: anObject) }.
	^ version
]

{ #category : 'applying' }
GossipMemberState >> setKey: aString value: anObject version: aVersion [
	"What arrived: the key with the version its member gave it."

	tombstones removeKey: aString ifAbsent: [  ].
	entries at: aString put: { aVersion. (self class treeCopyOf: anObject) }
]

{ #category : 'reading' }
GossipMemberState >> tombstoneKeys [

	^ tombstones keys
]

{ #category : 'reading' }
GossipMemberState >> valueOfKey: aString ifAbsent: aBlock [

	^ (entries at: aString ifAbsent: [ ^ aBlock value ]) second
]

{ #category : 'reading' }
GossipMemberState >> versionOfKey: aString [
	"Nil for a key that is not held."

	^ (entries at: aString ifAbsent: [ ^ nil ]) first
]

{ #category : 'reading' }
GossipMemberState >> versionOfTombstone: aString [
	"Nil for a key that has no tombstone."

	^ (tombstones at: aString ifAbsent: [ ^ nil ]) first
]
