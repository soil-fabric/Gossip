"
Over real sockets on localhost: a datagram is read while the image is busy.

The busy part is a process at the usual priority that computes without ever waiting - what a long backup looks like to the scheduler. A receiver below it would read nothing until that work is done; one above it has the message in hand before.

Only up to Pharo 13: from Pharo 14 on the VM does not wake a socket's waiter while the image computes, whatever its priority, so there it is skipped.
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
	"From Pharo 14 on, with VM 12, a socket reports its data only once the image
	is idle: a process waiting on it is not woken while another computes, at any
	priority, though a Delay still is (measured 2026-12-12, VM v12.0.8). Raising
	the receiver does not help there, and this test says so by being skipped."
	SystemVersion current major >= 14 ifTrue: [
		^ self skip: 'the VM signals socket data only when the image is idle' ].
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
