"
A key and its value that do not fit a datagram of the budget even when it carries nothing else: the smallest datagram that can carry the entry is larger than the budget. Signalled when the key is written (Gossiper>>stateAt:put:) by the scuttlebutt protocol, and nothing is stored; an entry like that would be the first of its member that a datagram can not take, and every datagram would leave the member out.
"
Class {
	#name : 'GossipEntryTooLarge',
	#superclass : 'Error',
	#instVars : [
		'key',
		'size',
		'budget'
	],
	#category : 'Gossip',
	#package : 'Gossip'
}

{ #category : 'accessing' }
GossipEntryTooLarge >> budget [

	^ budget
]

{ #category : 'accessing' }
GossipEntryTooLarge >> budget: anInteger [

	budget := anInteger
]

{ #category : 'accessing' }
GossipEntryTooLarge >> key [

	^ key
]

{ #category : 'accessing' }
GossipEntryTooLarge >> key: aString [

	key := aString
]

{ #category : 'accessing' }
GossipEntryTooLarge >> messageText [

	^ messageText ifNil: [
		  'the entry ' , key printString , ' takes a datagram of ' , size printString
		  , ' bytes at least, and the budget of a datagram is '
		  , budget printString ]
]

{ #category : 'accessing' }
GossipEntryTooLarge >> size [
	"The size of the smallest datagram that can carry the entry."

	^ size
]

{ #category : 'accessing' }
GossipEntryTooLarge >> size: anInteger [

	size := anInteger
]
