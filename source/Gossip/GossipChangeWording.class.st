"
How a change of an application value is put into a line of the log: a scalar outright, with the old value if there was one, a list as the difference of what came and what went, cut off after a few. Both protocols say their changes with these words (GossipEndpoints and GossipMemberTable) and neither depends on the model of the other for it, so what the log reads like does not change with the protocol. It holds no state.
"
Class {
	#name : 'GossipChangeWording',
	#superclass : 'Object',
	#category : 'Gossip',
	#package : 'Gossip'
}

{ #category : 'logging' }
GossipChangeWording >> isListLike: aValue [
	"A value that is worth saying as a difference rather than in full. A String is a
	collection and is not one of these."

	^ aValue isCollection and: [ aValue isString not ]
]

{ #category : 'logging' }
GossipChangeWording >> logDifferenceLimit [
	"How many comings and goings a single line carries before it says how many more
	there were. Eight, because a line has to stay readable in a syslog - and because
	a difference longer than that is not a change one reads item by item anyway."

	^ 8
]

{ #category : 'logging' }
GossipChangeWording >> said: aValue against: anOldValueOrNil [
	"How a value is put into a line. A scalar is said outright, the old one and the
	new one, which is what this log has always done and reads best for a type or an
	endpoint.

	A collection is said as a **difference**, because printing both sides in full is
	how a log turns into a wall: an image that publishes the databases it holds open
	would print the whole set twice on every open and every close, on every member
	that hears it. What is wanted there is what came and what went, and at rest
	nothing is printed at all because nothing moved.

	Long differences are cut off. A member that comes back publishes everything it
	has at once, and that line should stay a line."

	| old added removed parts |
	(self isListLike: aValue) ifFalse: [
		^ anOldValueOrNil
			  ifNil: [ aValue printString ]
			  ifNotNil: [ 'from ' , anOldValueOrNil printString , ' to '
				  , aValue printString ] ].
	old := (self isListLike: anOldValueOrNil)
		       ifTrue: [ anOldValueOrNil asArray ]
		       ifFalse: [ #(  ) ].
	added := aValue asArray reject: [ :each | old includes: each ].
	removed := old reject: [ :each | aValue includes: each ].
	parts := (added collect: [ :each | '+' , each printString ])
	         , (removed collect: [ :each | '-' , each printString ]).
	parts size > self logDifferenceLimit ifTrue: [
		^ (' ' join: (parts first: self logDifferenceLimit)) , ' and '
		  , (parts size - self logDifferenceLimit) printString , ' more' ].
	^ ' ' join: parts
]
