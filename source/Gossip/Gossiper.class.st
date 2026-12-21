Class {
	#name : 'Gossiper',
	#superclass : 'Object',
	#instVars : [
		'server',
		'sender',
		'endpoints',
		'seedNodes',
		'generation',
		'process',
		'duration',
		'running',
		'clock',
		'traffic',
		'protocol',
		'cluster',
		'budget',
		'random',
		'tombstoneGracePeriod'
	],
	#classInstVars : [
		'instance'
	],
	#category : 'Gossip',
	#package : 'Gossip'
}

{ #category : 'accessing' }
Gossiper class >> instance [ 
	^ instance ifNil: [ 
		instance := self new ]
]

{ #category : 'not defined protocol' }
Gossiper >> addToList: aKey item: anItem [
	| holder list |
	self assertListValuesAreSupported.
	holder := self localEndpointState applicationStateAt: aKey ifAbsentPut: [ GossipApplicationState new ].
	list := holder value ifNil: [ GossipListValue new ].
	list add: anItem.
	self localEndpointState applicationStateAt: aKey put: list
]

{ #category : 'accessing' }
Gossiper >> address [
	^ self server address
]

{ #category : 'accessing' }
Gossiper >> address: address [ 
	self server address: address
]

{ #category : 'private' }
Gossiper >> assertKeysCanBeRemoved [

	self protocol canRemoveKeys ifFalse: [
		self error: 'the protocol ' , self protocolName printString
			, ' cannot delete a key' ]
]

{ #category : 'private' }
Gossiper >> assertListValuesAreSupported [

	self protocol acceptsListValues ifFalse: [
		self error: 'the protocol ' , self protocolName printString
			, ' does not carry list values' ]
]

{ #category : 'accessing' }
Gossiper >> budget [
	"How many bytes the text of one datagram may have, head included. A cluster has
	one budget: a member that packs for a smaller one than the others leaves an
	entry hanging at the one that has to read it, so it is no key of the
	configuration. Only the scuttlebutt protocol keeps to it."

	^ budget ifNil: [ self defaultBudget ]
]

{ #category : 'accessing' }
Gossiper >> budget: anInteger [

	budget := anInteger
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
	"Which cluster this gossiper belongs to, as a String. A protocol that names the
	cluster in what it writes throws away what names another; the legacy protocol
	does not name it at all. One cluster, 'default', until it is set."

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
Gossiper >> defaultTombstoneGracePeriod [
	"How long a deletion is kept, as chitchat has it. It decides how much room tombstones take and how far behind a member may fall before it is sent the whole state of another instead of the rest; it does not decide whether a deleted key can come back, so images of one cluster may have different periods."

	^ 15 minutes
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
	"What goes on the wire for a message, whatever the transport: the protocol
	writes it."

	^ self protocol encode: aGossipMessage
]

{ #category : 'accessing' }
Gossiper >> endpoints [
	"The model of the legacy protocol, which it holds for it (GossipEndpoints). The
	scuttlebutt protocol has a model of its own and leaves this one empty; what is
	read of the members is asked through #memberEndpoints and the readers beside it,
	whichever protocol is spoken."

	^ endpoints ifNil: [ 
		endpoints := GossipEndpoints new
			gossiper: self;
			yourself ]
]

{ #category : 'accessing' }
Gossiper >> generation [
	^ generation 
]

{ #category : 'private' }
Gossiper >> forgetEndpoints [
	"The model of the legacy protocol, thrown away: what a restart does to it."

	endpoints := nil
]

{ #category : 'as yet unclassified' }
Gossiper >> gossip [
	| message |
	"The protocol moves the heartbeat and stamps this image as seen: it is seen
	whenever it speaks, so the answer to 'when last seen' is the same kind of answer
	for every member, its own entry included."
	self protocol beat.
	message := self protocol synMessageFrom: self localEndpoint.
	self randomNodes do: [ :endpoint |
		self sendMessage: message to: endpoint ]
]

{ #category : 'initialization' }
Gossiper >> initialize [ 
	super initialize.
	running := false.
	generation := self newGeneration
]

{ #category : 'private' }
Gossiper >> installProtocolNamed: aSymbol [

	protocol := (GossipProtocol named: aSymbol)
		            gossiper: self;
		            yourself.
	^ protocol
]

{ #category : 'reading members' }
Gossiper >> knowsMember: aGossipEndpoint [
	"Whether this image has heard of that member. Its own entry counts once it has
	touched its own state."

	^ self protocol knowsMember: aGossipEndpoint
]

{ #category : 'reading members' }
Gossiper >> lastSeenOfMember: aGossipEndpoint [
	"When this image last saw that member's own heartbeat move forward, by this
	gossiper's clock, or nil while nothing has ever been heard from it. Purely local
	knowledge, and an observation rather than a judgement."

	^ self protocol lastSeenOfMember: aGossipEndpoint
]

{ #category : 'accessing' }
Gossiper >> localEndpoint [
	^ self server endpoint
]

{ #category : 'accessing' }
Gossiper >> localEndpointState [
	"The state of this image in the model of the legacy protocol. A protocol with a
	model of its own does not have one, and says so."

	^ self protocol localEndpointState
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
	"Every member this image has heard of, as GossipEndpoints, its own included once
	it has touched its own state."

	^ self protocol memberEndpoints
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

{ #category : 'instance creation' }
Gossiper >> newMessage: aClass [ 
	^ aClass new
		sender: self localEndpoint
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

{ #category : 'accessing' }
Gossiper >> publishedPort: anInteger [ 
	"What the others are told to answer to, when that is not the port the socket
	binds. See GossipServer>>publishedPort."

	self server publishedPort: anInteger
]

{ #category : 'printing' }
Gossiper >> printOn: aStream [ 
	aStream << 'gossiper: ' << self localEndpoint asString
]

{ #category : 'accessing' }
Gossiper >> protocol [
	"What this gossiper says and how: the scuttlebutt protocol until another is
	chosen by #protocolName:."

	^ protocol ifNil: [ self installProtocolNamed: #scuttlebutt ]
]

{ #category : 'accessing' }
Gossiper >> protocolName [

	^ self protocol name
]

{ #category : 'accessing' }
Gossiper >> protocolName: aSymbol [
	"Choose the protocol by name: #legacy or #scuttlebutt (GossipProtocol class>>names).
	Before the gossiper runs, not while it does: the images of a cluster change over
	together, and one that changes its format in the middle of a conversation is no
	use to anybody. A name that is not known is an error here, not at the first
	datagram."

	running ifTrue: [
		^ self error: 'the protocol is chosen before the gossiper runs' ].
	self installProtocolNamed: aSymbol
]

{ #category : 'gossiping' }
Gossiper >> gossipTargetCount [
	"How many images this one speaks to in a round. Three, whatever the cluster
	knows: what a round costs has to stay flat while the membership grows, and that
	is the whole point of gossip."

	^ 3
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

{ #category : 'as yet unclassified' }
Gossiper >> received: aString from: endpoint [
	"One datagram, read by the protocol and handed back as a message to
	#receivedMessage:from: - or thrown away by it."

	self protocol receive: aString from: endpoint
]

{ #category : 'as yet unclassified' }
Gossiper >> receivedMessage: aMessage from: endpoint [
	"What a message is, and so what is done with it, is the protocol's."

	self protocol process: aMessage from: endpoint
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
	one door a test goes through, whatever the protocol keeps behind it."

	self protocol
		recordMember: aGossipEndpoint
		values: aDictionary
		seenAt: aDateAndTimeOrNil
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

{ #category : 'accessing' }
Gossiper >> removeStateAt: aString [
	"What this image says under that key is gone for the others as well: they are told, and read it as absent. A key that is not there, or that is deleted already, is left as it is and counts no version. The protocol legacy cannot do this and signals; #canRemoveKeys of the protocol says which."

	self assertKeysCanBeRemoved.
	self protocol removeOwnKey: aString
]

{ #category : 'not defined protocol' }
Gossiper >> removeFromList: aKey item: anItem [
	| holder list |
	self assertListValuesAreSupported.
	holder := self localEndpointState applicationStateAt: aKey ifAbsentPut: [ GossipApplicationState new ].
	list := holder value ifNil: [ GossipListValue new ].
	list remove: anItem.
	self localEndpointState applicationStateAt: aKey put: list
]

{ #category : 'gossiping' }
Gossiper >> restart [
	"What a restart does to a gossiper, without a process being restarted: whatever
	it had learned is gone, and it comes back under the same endpoint as a new
	incarnation.

	That is all a restart is as far as the protocol is concerned. The others
	recognise the higher generation and replace what they held rather than merging
	it, in either protocol.

	The socket is not touched: whether this gossiper runs and where it listens is the
	caller's business, and in a simulation there is no socket at all. Which is the
	point of having this - a gossiper wired into a model cannot be swapped for a
	fresh one the way a test holding two objects can."

	generation := self newGeneration.
	self protocol restart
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
Gossiper >> start [ 
	self server run.
	self run
]

{ #category : 'accessing' }
Gossiper >> stateAt: aString [
	"What this image says under that key. A key it has not written is an error."

	^ self protocol ownValueOfKey: aString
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
Gossiper >> stateAt: key put: value [

	self protocol checkValue: value ofKey: key.
	self protocol writeOwnKey: key value: value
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

{ #category : 'accessing' }
Gossiper >> traffic [
	"What this gossiper has sent, received and thrown away since it started, kept
	by the one object its sender and its server count into."

	^ traffic ifNil: [ traffic := GossipTraffic new ]
]

{ #category : 'encoding' }
Gossiper >> trafficKindOf: aMessage [
	"The kind a message is counted under in GossipTraffic: the protocol knows what a
	message is."

	^ self protocol trafficKindOf: aMessage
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

	^ self protocol
		  valueOfKey: aString
		  atMember: aGossipEndpoint
		  ifAbsent: aBlock
]

{ #category : 'reading members' }
Gossiper >> valuesWithKeyPrefix: aString atMember: aGossipEndpoint [
	"Every key of that member that starts with the prefix, with its value, as a new
	Dictionary: key -> value, the key whole. Empty for an unknown member and for a
	prefix nothing starts with."

	^ self protocol valuesWithKeyPrefix: aString atMember: aGossipEndpoint
]

{ #category : 'test support' }
Gossiper >> versionOfKey: aString atMember: aGossipEndpoint [
	"The version that member's key stands at here, or nil when the member or the key
	is not known. What a test asks to see that writing the same value again was
	passed over: the version did not move."

	^ self protocol versionOfKey: aString atMember: aGossipEndpoint
]
