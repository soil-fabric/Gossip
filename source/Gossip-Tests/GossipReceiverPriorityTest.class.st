"
Over real sockets on localhost: a datagram is read while the image is busy.

The busy part is a process at the usual priority that computes without ever waiting - what a long backup looks like to the scheduler. A receiver below it would read nothing until that work is done; one above it has the message in hand before.
"
Class {
	#name : 'GossipReceiverPriorityTest',
	#superclass : 'TestCase',
	#instVars : [
		'node',
		'sender'
	],
	#category : 'Gossip-Tests',
	#package : 'Gossip-Tests'
}

{ #category : 'running' }
GossipReceiverPriorityTest >> setUp [

	super setUp.
	node := TestGossiper new
		        address: #[ 127 0 0 1 ];
		        port: 19831;
		        yourself.
	sender := Gossiper new
		          address: #[ 127 0 0 1 ];
		          port: 19832;
		          seedNodes: { node localEndpoint };
		          yourself.
	node server run.
	sender server run
]

{ #category : 'running' }
GossipReceiverPriorityTest >> tearDown [

	sender stop.
	node stop.
	super tearDown
]

{ #category : 'tests' }
GossipReceiverPriorityTest >> testADatagramIsReadWhileTheImageIsBusy [

	| done readWhileBusy |
	done := Semaphore new.
	[
	| deadline |
	sender gossip.
	deadline := Time millisecondClockValue + 1000.
	[ node hasReceivedMessages or: [ Time millisecondClockValue > deadline ] ]
		whileFalse.
	readWhileBusy := node hasReceivedMessages.
	done signal ] forkAt: Processor userSchedulingPriority.
	done wait.
	self assert: readWhileBusy
]
