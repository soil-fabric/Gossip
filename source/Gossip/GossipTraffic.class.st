"
What one gossiper has put on the wire and taken off it since it started, as plain
integers. It exists to be measured, not to steer anything: nothing in Gossip reads
these numbers back.

Sent datagrams are counted per kind of message - syn, ack, ack2, and #other for a
message class that names none - as how many, how many bytes in all, the largest, and
how many were larger than the oversize threshold. The threshold is the size beyond
which a datagram no longer fits the MTU of the overlay (Nebula: 1280) and IP
fragments it. Received datagrams are counted as a whole, and the three kinds of
datagram that are thrown away are counted apart: one that filled the buffer, one that
could not be read, and one that was not meant for this gossiper (another cluster or
format).

The counters are filled on the sending path once a second to three targets, so
recording is integer additions on slots allocated once: no block, no dictionary.
There is no lock. A kind is in practice written from one process (syn by the gossip
loop, ack and ack2 by the receiver), so a lost increment would need two writers on
one kind; the counters are a measurement and not an account.
"
Class {
	#name : 'GossipTraffic',
	#superclass : 'Object',
	#instVars : [
		'sentDatagrams',
		'sentBytes',
		'sentLargest',
		'sentOversize',
		'receivedDatagrams',
		'receivedBytes',
		'droppedBufferFilled',
		'droppedForeign',
		'droppedUnreadable',
		'oversizeThreshold'
	],
	#category : 'Gossip',
	#package : 'Gossip'
}

{ #category : 'accessing' }
GossipTraffic >> defaultOversizeThreshold [
	"The MTU of the Nebula overlay."

	^ 1280
]

{ #category : 'private' }
GossipTraffic >> indexOfKind: aSymbol [

	aSymbol == #syn ifTrue: [ ^ 1 ].
	aSymbol == #ack ifTrue: [ ^ 2 ].
	aSymbol == #ack2 ifTrue: [ ^ 3 ].
	^ 4
]

{ #category : 'initialization' }
GossipTraffic >> initialize [

	super initialize.
	sentDatagrams := Array new: 4 withAll: 0.
	sentBytes := Array new: 4 withAll: 0.
	sentLargest := Array new: 4 withAll: 0.
	sentOversize := Array new: 4 withAll: 0.
	receivedDatagrams := 0.
	receivedBytes := 0.
	droppedBufferFilled := 0.
	droppedForeign := 0.
	droppedUnreadable := 0
]

{ #category : 'accessing' }
GossipTraffic >> kinds [

	^ #( #syn #ack #ack2 #other )
]

{ #category : 'accessing' }
GossipTraffic >> oversizeThreshold [

	^ oversizeThreshold ifNil: [ self defaultOversizeThreshold ]
]

{ #category : 'accessing' }
GossipTraffic >> oversizeThreshold: anInteger [
	"A datagram of more bytes than this is counted as oversize."

	oversizeThreshold := anInteger
]

{ #category : 'recording' }
GossipTraffic >> recordDroppedBufferFilled [

	droppedBufferFilled := droppedBufferFilled + 1
]

{ #category : 'recording' }
GossipTraffic >> recordDroppedForeign [
	"A datagram that reads as a message but is not for this gossiper: another
	cluster, another format version, a datagram that is not plain data."

	droppedForeign := droppedForeign + 1
]

{ #category : 'recording' }
GossipTraffic >> recordDroppedUnreadable [

	droppedUnreadable := droppedUnreadable + 1
]

{ #category : 'recording' }
GossipTraffic >> recordReceived: aSize [

	receivedDatagrams := receivedDatagrams + 1.
	receivedBytes := receivedBytes + aSize
]

{ #category : 'recording' }
GossipTraffic >> recordSent: aSize kind: aSymbol [
	| index |
	index := self indexOfKind: aSymbol.
	sentDatagrams at: index put: (sentDatagrams at: index) + 1.
	sentBytes at: index put: (sentBytes at: index) + aSize.
	aSize > (sentLargest at: index) ifTrue: [
		sentLargest at: index put: aSize ].
	aSize > self oversizeThreshold ifTrue: [
		sentOversize at: index put: (sentOversize at: index) + 1 ]
]

{ #category : 'accessing' }
GossipTraffic >> snapshot [
	"The counters as plain data, flat, with string keys and integer values, so that
	whoever publishes them can do so as they are."

	| snapshot |
	snapshot := Dictionary new.
	self kinds withIndexDo: [ :kind :index |
		snapshot
			at: 'sent.' , kind , '.datagrams' put: (sentDatagrams at: index);
			at: 'sent.' , kind , '.bytes' put: (sentBytes at: index);
			at: 'sent.' , kind , '.largest' put: (sentLargest at: index);
			at: 'sent.' , kind , '.oversize' put: (sentOversize at: index) ].
	snapshot
		at: 'received.datagrams' put: receivedDatagrams;
		at: 'received.bytes' put: receivedBytes;
		at: 'dropped.bufferFilled' put: droppedBufferFilled;
		at: 'dropped.foreign' put: droppedForeign;
		at: 'dropped.unreadable' put: droppedUnreadable;
		at: 'oversizeThreshold' put: self oversizeThreshold.
	^ snapshot
]
