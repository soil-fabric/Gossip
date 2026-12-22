"
A member of a gossiping cluster. It keeps the transport (the socket), the loop, the seeds, whom it talks to, the clock, the log, the counters and, in a GossipMemberTable, what it has heard of the members.

The messages follow Scuttlebutt: a message is plain data, an Array in STON, and carries no class name, and the state behind it is a model of its own (GossipMemberTable).

    [ formatVersion, cluster, kind, sender, ... ]

The first four places are the head and stay as they are whatever comes after. The format version is an Integer, 2. The cluster is a String, the kind is 'syn', 'ack' or 'ack2', the sender is the endpoint as a String 'a.b.c.d:port' or nil for an observer, which is answered where its datagram came from. What follows depends on the kind, and each part is an Array of its own:

    syn    [ ..., digests, held ]
    ack    [ ..., digests, deltas ]
    ack2   [ ..., deltas ]
    digest [ endpoint, generation, heartbeat, maxVersion, lastGcVersion ]
    delta  [ endpoint, generation, heartbeat, fromVersionExcluded, maxVersion, lastGcVersion, entries ]
    entry  [ key, version, value ] for a key that is set, [ key, version ] for a key that was deleted (a tombstone)

A later field is added at the end of a digest or a delta, and a part that is new after the existing ones, so that no place of the head moves. Every stage speaks this protocol, so a change of the format takes a new format version.

A datagram has a budget (Gossiper>>budget, 1200 bytes unless set): the length of the text of every message, head included, is counted exactly while it is put together (GossipPacker) and is never over it, whatever the cluster holds.
 - A syn names this image's own digest and then as many of the others as fit, drawn each time, and says in its last place, held, how many members this image holds. When that is the number of digests the syn is complete; a member that a complete syn does not mention is one its sender does not know, and the answer carries it from the start. A syn that names fewer is incomplete, and a member it does not mention is left alone: it may be known to the sender and only not drawn. A digest of a member that the receiver does not know is asked for in either case. The syn of an observer, which names no sender, is always taken as complete whatever its last place says: an observer is in no table and hears no syns, so nobody else would ever tell it of a member it did not name, and everything it leaves out is sent from the start, over several rounds as for any newcomer.
 - An ack takes the requests first but no more than half of the budget while deltas are owed, then the deltas; an ack2 takes deltas. The deltas are packed in the order of what the other side lacks, those it does not know first, and a delta that does not fit is cut after its last entry that does, with the version of that entry as its maxVersion. A member whose first entry does not fit is left out and the next is tried. What is left out is asked for again, by the next syn.
 - A key whose entry would not fit the smallest ack that can carry it is refused when it is written (GossipEntryTooLarge).
 - A key is deleted with Gossiper>>removeStateAt:, which leaves a tombstone, an entry of two places, [ key, version ]. It is kept for the grace period of the gossiper by each image that learns of it and then cleared away, and the lastGcVersion of the member rises to its version; whoever stands behind that mark is sent the state from the start. No time travels. A key that is not there, or is deleted already, is not deleted again and counts no version.

A message is that Array and nothing else: it is built here, written by STON, read back by STON and compared here, with no object of this package in between. The heartbeat is a counter of its own and travels in the digests; a delta carries the heartbeat its member has, to be read like that of a digest, but a heartbeat alone never makes one. A value has to be plain data - a String, an Integer, a Boolean, nil, an Array or a Dictionary of these. A value that is not is refused when it is written (Gossiper>>stateAt:put:).

A datagram that does not start with an opening bracket, is in another format version or names another cluster is thrown away: counted (GossipTraffic>>recordDroppedForeign) and logged once for each sender that sent it, not once for each datagram.
"
Class {
	#name : 'Gossiper',
	#superclass : 'Object',
	#instVars : [
		'server',
		'sender',
		'seedNodes',
		'generation',
		'process',
		'duration',
		'running',
		'clock',
		'traffic',
		'cluster',
		'budget',
		'random',
		'tombstoneGracePeriod',
		'discardedSenders',
		'table'
	],
	#classInstVars : [
		'instance'
	],
	#category : 'Gossip',
	#package : 'Gossip'
}

{ #category : 'accessing' }
Gossiper class >> formatVersion [
	"The first place of every message. 1 is the format with no version at all, the
	an older one with no version."

	^ 2
]

{ #category : 'accessing' }
Gossiper class >> instance [ 
	^ instance ifNil: [ 
		instance := self new ]
]

{ #category : 'accessing' }
Gossiper class >> widestEndpointText [
	"The longest an endpoint can be written: four numbers of three digits and a port of five."

	^ '255.255.255.255:65535'
]

{ #category : 'accessing' }
Gossiper class >> widestHeartbeat [
	"A heartbeat of ten digits, which a member that beats once a second reaches after three hundred years."

	^ 9999999999
]

{ #category : 'accessing' }
Gossiper >> address [
	^ self server address
]

{ #category : 'accessing' }
Gossiper >> address: address [ 
	self server address: address
]

{ #category : 'decoding' }
Gossiper >> addressFrom: aByteArray [
	"The bytes of an address as the kind of address this self has itself. A
	SocketAddress and a ByteArray with the same bytes are equal but have different
	hashes, and an endpoint is a key wherever it is kept as one: one read as the other
	kind would never be found. The class is not on the wire, the
	cluster is taken to use one kind."

	^ self localEndpoint address class withAll: aByteArray
]

{ #category : 'accessing' }
Gossiper >> budget [
	"How many bytes the text of one datagram may have, head included. A cluster has
	one budget: a member that packs for a smaller one than the others leaves an
	entry hanging at the one that has to read it, so it is no key of the
	configuration."

	^ budget ifNil: [ self defaultBudget ]
]

{ #category : 'accessing' }
Gossiper >> budget: anInteger [

	budget := anInteger
]

{ #category : 'accessing' }
Gossiper >> checkValue: aValue ofKey: aKey [
	"Plain data, and small enough that a datagram of the budget can carry the entry: a member whose first entry a datagram can not take is left out of every datagram, so the entry is refused here, where its writer can see it."

	| size |
	(self isPlainValue: aValue) ifFalse: [
		self error: 'the value of ' , aKey printString , ' is a '
			, aValue class name
			, ', and gossip carries plain data only: a String, an Integer, a Boolean, nil, an Array or a Dictionary of these' ].
	size := self sizeOfAckCarryingKey: aKey value: aValue.
	size > self budget ifTrue: [
		^ GossipEntryTooLarge new
			  key: aKey;
			  size: size;
			  budget: self budget;
			  signal ]
]

{ #category : 'gossiping' }
Gossiper >> clearTombstones [

	^ self table clearTombstones
]

{ #category : 'accessing' }
Gossiper >> clock [
	"Where this image reads the time for 'last seen'. In production the class
	DateAndTime itself, which already understands now; a test or a simulation puts
	its own clock here. One clock per reader, never a shared one - that is what
	keeps clock skew between images representable at all."
	^ clock ifNil: [ clock := DateAndTime ]
]

{ #category : 'accessing' }
Gossiper >> clock: anObject [
	clock := anObject
]

{ #category : 'accessing' }
Gossiper >> cluster [
	"Which cluster this gossiper belongs to, as a String. Every message names it,
	and what names another is thrown away. One cluster, 'default', until it is set."

	^ cluster ifNil: [ self defaultCluster ]
]

{ #category : 'accessing' }
Gossiper >> cluster: aString [

	aString isString ifFalse: [
		^ self error: 'a cluster is named by a String, not ' , aString printString ].
	cluster := aString
]

{ #category : 'accessing' }
Gossiper >> defaultBudget [
	"Under the 1280 bytes of the Nebula overlay (the oversize threshold), with room
	for the headers of IP and UDP."

	^ 1200
]

{ #category : 'accessing' }
Gossiper >> defaultCluster [

	^ 'default'
]

{ #category : 'accessing' }
Gossiper >> defaultDuration [
	^ 1 second
]

{ #category : 'accessing' }
Gossiper >> defaultTombstoneGracePeriod [
	"How long a deletion is kept, as chitchat has it. It decides how much room tombstones take and how far behind a member may fall before it is sent the whole state of another instead of the rest; it does not decide whether a deleted key can come back, so images of one cluster may have different periods."

	^ 15 minutes
]

{ #category : 'decoding' }
Gossiper >> discard: aReason from: anEndpoint [
	"Counted every time, said once for each sender. A sender that is configured
	wrongly sends every second, and a line a second is what the log of this package
	was cleared of on 2026-09-23."

	| sender |
	self traffic recordDroppedForeign.
	sender := anEndpoint printString.
	(discardedSenders includes: sender) ifTrue: [ ^ self ].
	discardedSenders size >= self rememberedSenderLimit ifTrue: [
		discardedSenders := Set new ].
	discardedSenders add: sender.
	self log: 'dropped a datagram from ' , sender , ': ' , aReason
		, '; later ones from it are dropped without a line'
]

{ #category : 'accessing' }
Gossiper >> duration [

	^ duration ifNil: [ 
		duration := self defaultDuration ]
]

{ #category : 'accessing' }
Gossiper >> duration: anObject [

	duration := anObject
]

{ #category : 'encoding' }
Gossiper >> encode: aGossipMessage [
	"What goes on the wire for a message, whatever the transport."

	^ STON toString: aGossipMessage
]

{ #category : 'decoding' }
Gossiper >> endpointFrom: aString [

	| colon |
	colon := aString lastIndexOf: $:.
	colon = 0 ifTrue: [ ^ self error: 'not an endpoint: ' , aString printString ].
	^ GossipEndpoint
		  address: (self addressFrom: (((aString copyFrom: 1 to: colon - 1)
				     substrings: '.') collect: #asInteger) asByteArray)
		  port: (aString copyFrom: colon + 1 to: aString size) asInteger
]

{ #category : 'decoding' }
Gossiper >> expectedSizeOfKind: aString [
	"How many places a message of that kind has, head included; nil for a kind there is not."

	aString = 'syn' ifTrue: [ ^ 6 ].
	aString = 'ack' ifTrue: [ ^ 6 ].
	aString = 'ack2' ifTrue: [ ^ 5 ].
	^ nil
]

{ #category : 'accessing' }
Gossiper >> generation [
	^ generation 
]

{ #category : 'gossiping' }
Gossiper >> gossip [
	"The heartbeat moves and this image is stamped as seen: it is seen whenever it
	speaks, so the answer to 'when last seen' is the same kind of answer for every
	member, its own entry included."

	| message |
	self table beat.
	message := self synMessageFrom: self localEndpoint.
	self randomNodes do: [ :endpoint |
		self sendMessage: message to: endpoint ]
]

{ #category : 'gossiping' }
Gossiper >> gossipTargetCount [
	"How many images this one speaks to in a round. Three, whatever the cluster
	knows: what a round costs has to stay flat while the membership grows, and that
	is the whole point of gossip."

	^ 3
]

{ #category : 'encoding' }
Gossiper >> headOfKind: aString [
	"The head of a message this image sends."

	^ {
		  self class formatVersion.
		  self cluster.
		  aString.
		  (self wireEndpoint: self localEndpoint) }
]

{ #category : 'initialization' }
Gossiper >> initialize [ 
	super initialize.
	running := false.
	generation := self newGeneration.
	discardedSenders := Set new
]

{ #category : 'testing' }
Gossiper >> isPlainValue: anObject [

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
Gossiper >> knowsMember: aGossipEndpoint [
	"Whether this image has heard of that member. Its own entry counts once it has
	touched its own state."

	table ifNil: [ ^ false ].
	^ (table
		   memberAt: (self wireEndpoint: aGossipEndpoint)
		   ifAbsent: [ nil ]) notNil
]

{ #category : 'reading members' }
Gossiper >> lastSeenOfMember: aGossipEndpoint [
	"When this image last saw that member's own heartbeat move forward, by this
	gossiper's clock, or nil while nothing has ever been heard from it. Purely local
	knowledge, and an observation rather than a judgement."

	^ self table lastSeenOf: (self wireEndpoint: aGossipEndpoint)
]

{ #category : 'accessing' }
Gossiper >> localEndpoint [
	^ self server endpoint
]

{ #category : 'private' }
Gossiper >> log: aString [
	"Through Beacon rather than straight onto the Transcript. The Transcript is one
	possible listener, not the channel itself: an image that wants these lines
	elsewhere - a file, a collector, nowhere at all - says so by registering a
	logger, and does not have to reach into Gossip to do it.

	The speaker is named in the line because the listener cannot know it: several
	gossipers can run in one image, and in the tests here they do."

	GossipSignal emit: self localEndpoint asString , ': ' , aString
]

{ #category : 'reading members' }
Gossiper >> memberEndpoints [
	"Every member this image has heard of, as GossipEndpoint objects, its own included once
	it has touched its own state."

	^ self table addresses collect: [ :each | self endpointFrom: each ]
]

{ #category : 'gossiping' }
Gossiper >> newGeneration [
	"A number for this incarnation: higher than the one before it, and ordering
	sensibly against what other images draw. The wall clock in milliseconds does
	both. It is raised past the previous one where it has to be, because two
	incarnations can fall in the same millisecond - not in a deployment, easily in a
	simulation."

	^ (Time microsecondClockValue / 1000) rounded
	  max: (generation ifNil: [ 0 ]) + 1
]

{ #category : 'accessing' }
Gossiper >> oversizeThreshold [
	"Datagrams of more bytes than this are counted as oversize, which is to say as
	fragmented on the way. 1280 unless set: the MTU of the Nebula overlay."

	^ self traffic oversizeThreshold
]

{ #category : 'accessing' }
Gossiper >> oversizeThreshold: anInteger [

	self traffic oversizeThreshold: anInteger
]

{ #category : 'accessing' }
Gossiper >> port: anInteger [ 
	self server port: anInteger 
]

{ #category : 'printing' }
Gossiper >> printOn: aStream [ 
	aStream << 'gossiper: ' << self localEndpoint asString
]

{ #category : 'decoding' }
Gossiper >> processAck: anArray [

	| packer sender |
	self table applyDeltas: (anArray at: 6).
	sender := (anArray at: 4) ifNil: [ ^ self ].
	packer := GossipPacker
		          budget: self budget
		          head: (self headOfKind: 'ack2')
		          parts: 1
		          tail: #(  ).
	self table packAnswerToAckDigests: (anArray at: 5) with: packer.
	self sendMessage: packer message to: (self endpointFrom: sender)
]

{ #category : 'decoding' }
Gossiper >> processSyn: anArray from: anEndpoint [

	| packer ack sender digests |
	digests := anArray at: 5.
	packer := GossipPacker
		          budget: self budget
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
		ifNil: [ self reply: ack to: anEndpoint ]
		ifNotNil: [ self sendMessage: ack to: (self endpointFrom: sender) ]
]

{ #category : 'accessing' }
Gossiper >> publishedPort: anInteger [ 
	"What the others are told to answer to, when that is not the port the socket
	binds. See GossipServer>>publishedPort."

	self server publishedPort: anInteger
]

{ #category : 'accessing' }
Gossiper >> random [
	"Where the choices come from that are not whom to talk to: in what order a datagram is packed among members that are alike. Made when it is first asked for, which in a simulation is inside the component, where a Random is seeded from the run; a test sets one with a seed."

	^ random ifNil: [ random := Random new ]
]

{ #category : 'accessing' }
Gossiper >> random: aRandom [

	random := aRandom
]

{ #category : 'gossiping' }
Gossiper >> randomNodes [
	"Whom this image talks to in this round: three at random out of everything it
	has learned, with a seed always among them.

	The seeds are the way in, not the conversation. Before anything is learned they
	are the only candidates there are; afterwards they are candidates like any
	other, and the one guarantee kept on top is that a seed is always in the set.
	That is what carries a returning image back into a cluster, and what keeps two
	halves that have only heard of each other through a third from drifting apart.

	This used to answer the seed list and nothing else, so an image spoke only ever
	to its seeds no matter how many members it knew. It did not show while every
	image seeded every other one; it shows the moment the seeds are a chosen few.

	A seed is put in place of one of the three rather than added to them: the set
	stays three however many members there are."

	| seeds candidates chosen |
	seeds := (self seedNodes ifNil: [ #(  ) ]) reject: [ :each |
		         each = self localEndpoint ].
	candidates := Set new.
	candidates
		addAll: self memberEndpoints;
		addAll: seeds;
		remove: self localEndpoint ifAbsent: [  ].
	candidates isEmpty ifTrue: [ ^ #(  ) ].
	chosen := ((candidates asArray shuffledBy: self random) first:
		           (self gossipTargetCount min: candidates size)) asOrderedCollection.
	(seeds isEmpty or: [
		 chosen anySatisfy: [ :each | seeds includes: each ] ]) ifFalse: [
		chosen at: chosen size put: (seeds atRandom: self random) ].
	^ chosen
]

{ #category : 'decoding' }
Gossiper >> received: aString from: endpoint [
	"One datagram: read, and handed to #receivedMessage:from:, or thrown away."

	| array size |
	(aString notEmpty and: [ aString first = $[ ]) ifFalse: [
		^ self discard: 'it is not in the plain format' from: endpoint ].
	array := STON fromString: aString.
	(array class == Array and: [ array size >= 4 ]) ifFalse: [
		^ self error: 'not a gossip message' ].
	array first = self class formatVersion ifFalse: [
		^ self
			  discard: 'format version ' , array first printString , ' is not '
				  , self class formatVersion printString
			  from: endpoint ].
	(array at: 2) = self cluster ifFalse: [
		^ self
			  discard: 'cluster ' , (array at: 2) printString , ' is not '
				  , self cluster printString
			  from: endpoint ].
	size := self expectedSizeOfKind: (array at: 3).
	size ifNil: [
		^ self error: 'unknown kind of message ' , (array at: 3) printString ].
	array size = size ifFalse: [
		^ self error: 'a message of kind ' , (array at: 3) , ' of ' , array size printString , ' places' ].
	self receivedMessage: array from: endpoint
]

{ #category : 'decoding' }
Gossiper >> receivedMessage: aMessage from: endpoint [
	"A syn is answered, to where it names as its sender or, if it names none, to where
	it came from. An ack is learned from and answered with an ack2, and an ack2 is
	learned from."

	| kind |
	kind := aMessage at: 3.
	kind = 'syn' ifTrue: [ ^ self processSyn: aMessage from: endpoint ].
	kind = 'ack' ifTrue: [ ^ self processAck: aMessage ].
	kind = 'ack2' ifTrue: [ ^ self table applyDeltas: (aMessage at: 5) ].
	^ self error: 'unknown kind of message ' , kind printString
]

{ #category : 'test support' }
Gossiper >> recordMember: aGossipEndpoint values: aDictionary seenAt: aDateAndTimeOrNil [
	"What a datagram would have left behind, without the datagram: that member with
	these values (key -> value) and, unless nil, that moment as when it was last seen.
	Whatever the member already held stays, the keys given are written over it. A
	member that is not known yet becomes known; with nil it stays never heard from.

	For tests that need other members to look at and have no use for a second
	gossiper. It lives here and not with the tests because the tests of Rhizome and of
	the applications load this package without Gossip-Tests, and because it is the
	one door a test goes through."

	self table
		recordMember: (self wireEndpoint: aGossipEndpoint)
		values: aDictionary
		seenAt: aDateAndTimeOrNil
]

{ #category : 'decoding' }
Gossiper >> rememberedSenderLimit [
	"How many senders are remembered as already said. Past it the memory starts
	over: a line said twice is better than a set that grows with whatever sends."

	^ 256
]

{ #category : 'accessing' }
Gossiper >> removeStateAt: aString [
	"What this image says under that key is gone for the others as well: they are told, and read it as absent. That is a tombstone at the next version, with the moment of this image's clock. A key that is not there, or that is deleted already, is left as it is and counts no version."

	self table ownState deleteKey: aString at: self clock now
]

{ #category : 'utilities - objectiveC' }
Gossiper >> reply: aGossipMessage to: anEndpoint [
	"Out of the socket this gossiper listens on, not the one it sends from. An answer
	to where a message came from has to leave the way that message arrived: a
	gateway that translated the question lets back only what comes from the
	address and port the question went to."

	| string |
	string := self encode: aGossipMessage.
	self server send: string to: anEndpoint.
	self traffic
		recordSent: string size
		kind: (self trafficKindOf: aGossipMessage)
]

{ #category : 'gossiping' }
Gossiper >> restart [
	"What a restart does to a gossiper, without a process being restarted: whatever
	it had learned is gone, and it comes back under the same endpoint as a new
	incarnation.

	That is all a restart is as far as gossip is concerned. The others
	recognise the higher generation and replace what they held rather than merging
	it.

	The socket is not touched: whether this gossiper runs and where it listens is the
	caller's business, and in a simulation there is no socket at all. Which is the
	point of having this - a gossiper wired into a model cannot be swapped for a
	fresh one the way a test holding two objects can."

	generation := self newGeneration.
	table := nil
]

{ #category : 'accessing' }
Gossiper >> run [
	running := true.
	process ifNotNil: [ process terminate ].
	process := [ self runLoop ] forkNamed: self localEndpoint printString, ' gossiper loop'
]

{ #category : 'accessing' }
Gossiper >> runLoop [
	[ running ] whileTrue: [
		self gossip.
		self duration wait ]
]

{ #category : 'accessing' }
Gossiper >> seedNodes [
	^ seedNodes
]

{ #category : 'accessing' }
Gossiper >> seedNodes: aCollection [ 
	seedNodes := aCollection
]

{ #category : 'utilities - objectiveC' }
Gossiper >> sendMessage: aGossipSimpleMessage to: endpoint [
	self
		sendMessage: aGossipSimpleMessage 
		toAdress: endpoint address 
		port: endpoint port 
]

{ #category : 'utilities - objectiveC' }
Gossiper >> sendMessage: aGossipSimpleMessage toAdress: aCollection port: anInteger [ 
	self sender 
		sendMessage: aGossipSimpleMessage 
		toAdress: aCollection 
		port: anInteger 
]

{ #category : 'accessing' }
Gossiper >> sender [
	^ sender ifNil: [ 
		sender := GossipSender new
			gossiper: self;
			traffic: self traffic;
			yourself  ]
]

{ #category : 'accessing' }
Gossiper >> server [ 
	^ server ifNil: [
		server := GossipServer new 
			gossiper: self;
			traffic: self traffic;
			yourself ]
]

{ #category : 'accessing' }
Gossiper >> sizeOfAckCarryingKey: aKey value: aValue [
	"The size of the smallest ack that can carry an entry of this image: the head, no digests and one node delta with only that entry. What is not known when the entry is written is taken as large as it can come to be, because the entry travels on in the ack of any member, which has an endpoint of its own, and the numbers grow: the endpoints are the widest there are, the heartbeat has ten digits, and the three versions of the delta have the width of the version of the entry. The generation is this image's."

	| member version delta |
	member := table ifNotNil: [ table memberAt: table ownAddress ifAbsent: [ nil ] ].
	version := member ifNil: [ 1 ] ifNotNil: [ member maxVersion + 1 ].
	delta := {
		         self class widestEndpointText.
		         self generation.
		         self class widestHeartbeat.
		         version.
		         version.
		         version.
		         { { aKey. version. aValue } } }.
	^ GossipPacker sizeOf: {
			  self class formatVersion.
			  self cluster.
			  'ack'.
			  self class widestEndpointText.
			  #(  ).
			  { delta } }
]

{ #category : 'accessing' }
Gossiper >> start [ 
	self server run.
	self run
]

{ #category : 'accessing' }
Gossiper >> stateAt: aString [
	"What this image says under that key. A key it has not written is an error."

	^ self table ownState
		  valueOfKey: aString
		  ifAbsent: [ KeyNotFound signal: 'state ' , aString printString , ' not found' ]
]

{ #category : 'accessing' }
Gossiper >> stateAt: key put: value [
	"This image says something under that key, from now on. A value that cannot be
	carried is refused here, to the writer, rather than at the first send."

	self checkValue: value ofKey: key.
	self table ownState setKey: key value: value
]

{ #category : 'accessing' }
Gossiper >> stop [
	"Leave the loop before closing the sockets, and make sure no process outlives
	this call. This used to close the sockets and leave the loop running, so a
	stopped gossiper kept sending into a destroyed socket every duration - which
	surfaces much later, and somewhere else, as a TestFailedByForkedProcess in
	whatever test happens to be running at the time."
	running := false.
	process ifNotNil: [ :p |
		p terminate.
		process := nil ].
	server ifNotNil: [ server stop ].
	sender ifNotNil: [ sender stop ]
]

{ #category : 'gossiping' }
Gossiper >> synMessageFrom: aSenderOrNil [
	"The digests of this image's own entry and of as many other members as the budget takes, drawn each time, and how many members are held, so that the other side can tell a syn that names all of them from one that does not."

	| packer |
	packer := GossipPacker
		          budget: self budget
		          head: {
				          self class formatVersion.
				          self cluster.
				          'syn'.
				          (aSenderOrNil ifNotNil: [ :each | self wireEndpoint: each ]) }
		          parts: 1
		          tail: { self table numberOfMembers }.
	self table packDigestsWith: packer part: 1.
	^ packer message
]

{ #category : 'accessing' }
Gossiper >> table [
	"What this image keeps of the members (GossipMemberTable)."

	^ table ifNil: [ table := GossipMemberTable for: self ]
]

{ #category : 'accessing' }
Gossiper >> tombstoneGracePeriod [
	"A Duration, by this image's own clock."

	^ tombstoneGracePeriod ifNil: [ self defaultTombstoneGracePeriod ]
]

{ #category : 'accessing' }
Gossiper >> tombstoneGracePeriod: aDuration [

	tombstoneGracePeriod := aDuration
]

{ #category : 'accessing' }
Gossiper >> traffic [
	"What this gossiper has sent, received and thrown away since it started, kept
	by the one object its sender and its server count into."

	^ traffic ifNil: [ traffic := GossipTraffic new ]
]

{ #category : 'encoding' }
Gossiper >> trafficKindOf: aMessage [
	"The kind a message is counted under in GossipTraffic: #syn, #ack or #ack2."

	^ (aMessage at: 3) asSymbol
]

{ #category : 'accessing' }
Gossiper >> trafficSnapshot [
	"The counters as a Dictionary of string keys and integers. See
	GossipTraffic>>snapshot."

	^ self traffic snapshot
]

{ #category : 'reading members' }
Gossiper >> valueOfKey: aString atMember: aGossipEndpoint ifAbsent: aBlock [
	"The value that member holds under that key. An unknown member and a known
	member without the key are the same to the reader: the block's answer."

	^ (self table
		   memberAt: (self wireEndpoint: aGossipEndpoint)
		   ifAbsent: [ ^ aBlock value ])
		  valueOfKey: aString
		  ifAbsent: aBlock
]

{ #category : 'reading members' }
Gossiper >> valuesWithKeyPrefix: aString atMember: aGossipEndpoint [
	"Every key of that member that starts with the prefix, with its value, as a new
	Dictionary: key -> value, the key whole. Empty for an unknown member and for a
	prefix nothing starts with."

	| values |
	values := Dictionary new.
	(self table
		 memberAt: (self wireEndpoint: aGossipEndpoint)
		 ifAbsent: [ ^ values ]) keysAndValuesDo: [ :key :value |
		(key beginsWith: aString) ifTrue: [ values at: key put: value ] ].
	^ values
]

{ #category : 'test support' }
Gossiper >> versionOfKey: aString atMember: aGossipEndpoint [
	"The version that member's key stands at here, or nil when the member or the key
	is not known. What a test asks to see that writing the same value again was
	passed over: the version did not move."

	^ (self table
		   memberAt: (self wireEndpoint: aGossipEndpoint)
		   ifAbsent: [ ^ nil ]) versionOfKey: aString
]

{ #category : 'encoding' }
Gossiper >> wireEndpoint: anEndpoint [

	^ anEndpoint printString
]
