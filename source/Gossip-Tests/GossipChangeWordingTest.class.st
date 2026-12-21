"
How a change of a value is put in a line of the log, said by GossipChangeWording: a scalar outright or from the old to the new, a list as what came and what went, cut off after the limit. Both protocols say their changes with it.
"
Class {
	#name : 'GossipChangeWordingTest',
	#superclass : 'TestCase',
	#category : 'Gossip-Tests',
	#package : 'Gossip-Tests'
}

{ #category : 'tests' }
GossipChangeWordingTest >> testAListIsSaidAsWhatCameAndWhatWent [

	self
		assert: (GossipChangeWording new said: #( 'b' 'c' ) against: #( 'a' 'b' ))
		equals: '+''c'' -''a'''
]

{ #category : 'tests' }
GossipChangeWordingTest >> testALongDifferenceIsCutOffAndSaysHowManyMoreThereWere [

	| wording said |
	wording := GossipChangeWording new.
	said := wording said: (1 to: wording logDifferenceLimit + 3) asArray against: nil.
	self assert: said equals: '+1 +2 +3 +4 +5 +6 +7 +8 and 3 more'
]

{ #category : 'tests' }
GossipChangeWordingTest >> testAScalarIsSaidOutrightOrFromTheOldToTheNew [

	| wording |
	wording := GossipChangeWording new.
	self assert: (wording said: 'x' against: nil) equals: '''x'''.
	self assert: (wording said: 'y' against: 'x') equals: 'from ''x'' to ''y'''
]

{ #category : 'tests' }
GossipChangeWordingTest >> testAStringIsNotAList [

	self deny: (GossipChangeWording new isListLike: 'abc').
	self assert: (GossipChangeWording new isListLike: #( 1 ))
]
