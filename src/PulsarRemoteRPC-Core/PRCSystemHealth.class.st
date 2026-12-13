"
What this image currently has running on behalf of PulsarRemoteRPC: how many sessions are open, how many servers are listening, how many announcement mirrors are watching the announcer, and how many processes are parked in PRC's own loops.

I exist because a session that closed without ending its loops stays reachable forever - a live process is a garbage-collection root, and it holds its session, that session's dispatcher and every class catalog it cached. Counts that do not come back to where they were after a session closes are that leak, and they are otherwise invisible.

Ask me for a report (report answers a Dictionary of counters) or for the individual counters. I only look: I never close, unsubscribe or terminate anything.
"
Class {
	#name : 'PRCSystemHealth',
	#superclass : 'Object',
	#category : 'PulsarRemoteRPC-Core',
	#package : 'PulsarRemoteRPC-Core'
}

{ #category : 'checking' }
PRCSystemHealth class >> isParkedInPrcLoop: aProcess [
	"The wait itself is in Semaphore or Socket, so it is the enclosing frame that names
	 the loop; the stack is only walked a bounded way because this answers about every
	 process in the image."

	| context depth |
	([ aProcess isTerminated not ]
		 on: Exception
		 do: [ :e | false ]) ifFalse: [ ^ false ].
	context := [ aProcess suspendedContext ]
		           on: Exception
		           do: [ :e | nil ].
	depth := 0.
	[ context notNil and: [ depth < 16 ] ] whileTrue: [
			([ self prcLoopSelectors includes: context selector ]
				 on: Exception
				 do: [ :e | false ]) ifTrue: [ ^ true ].
			context := [ context sender ]
				           on: Exception
				           do: [ :e | nil ].
			depth := depth + 1 ].
	^ false
]

{ #category : 'reporting' }
PRCSystemHealth class >> listeningChangeServiceCount [
	"Announcement mirrors that are still subscribed to this image's announcer. They are
	 subscribed for the sake of the sessions that asked for them, so once those sessions
	 are gone this has to be zero again."

	^ PRCAnnouncementService allInstances count: [ :each |
			  [ each isListening ]
				  on: Exception
				  do: [ :e | false ] ]
]

{ #category : 'reporting' }
PRCSystemHealth class >> liveSessionCount [
	"Sessions that can still carry requests. A server's accepted sessions and the
	 client connections of this image are both counted: each one is a pair of loops."

	| count |
	count := 0.
	PRCConnection allInstances do: [ :each |
			([ each isRunning ]
				 on: Exception
				 do: [ :e | false ]) ifTrue: [ count := count + 1 ] ].
	^ count
]

{ #category : 'reporting' }
PRCSystemHealth class >> prcLoopProcesses [
	"The processes themselves, as printStrings, so a caller can see which session is
	 still parked and go and close it."

	^ Process allInstances select: [ :each | self isParkedInPrcLoop: each ]
]

{ #category : 'checking' }
PRCSystemHealth class >> prcLoopSelectors [

	^ #(readLoop maintenanceLoop workFrom:wakeup:lane: acceptLoop timeoutLoop)
]

{ #category : 'reporting' }
PRCSystemHealth class >> prcProcessCount [
	"How many processes are parked in one of the loops an RPC session or server runs
	 for itself: readLoop and maintenanceLoop for a session, workFrom:wakeup:lane: for
	 its scheduler workers, acceptLoop for a server. A closed session is expected to
	 take all of its own back down; a number here that does not fall back after a close
	 is a leak, because a live process is a garbage-collection root and it keeps its
	 session, that session's dispatcher and every catalog the session cached."

	^ Process allInstances count: [ :each | self isParkedInPrcLoop: each ]
]

{ #category : 'reporting' }
PRCSystemHealth class >> report [
	"The counters worth looking at when the image is suspected of holding RPC state.
	 Keys are stable strings so a test or a caller can ask for one of them."

	^ Dictionary new
		  at: 'liveSessions' put: self liveSessionCount;
		  at: 'servers' put: self serverCount;
		  at: 'changeServicesListening' put: self listeningChangeServiceCount;
		  at: 'prcLoopProcesses' put: self prcProcessCount;
		  at: 'sessionsInImage' put: self sessionCount;
		  at: 'subscriptionsWithoutSubscriber' put: self subscriptionsWithoutSubscriberCount;
		  yourself
]

{ #category : 'reporting' }
PRCSystemHealth class >> serverCount [

	^ PRCServer allInstances count: [ :each |
			  [ each instVarNamed: #running ]
				  on: Exception
				  do: [ :e | false ] ]
]

{ #category : 'reporting' }
PRCSystemHealth class >> sessionCount [

	^ PRCConnection allInstances size
]

{ #category : 'reporting' }
PRCSystemHealth class >> subscriptionsWithoutSubscriberCount [
	"Announcer entries nobody can unsubscribe from any more: a subscription whose
	 subscriber is gone keeps whatever its action captured for as long as the announcer
	 lives, which is the shape a probe leaves behind when it subscribes without a
	 receiver to unsubscribe by. Reported rather than fatal, because other tools in the
	 image can account for one."

	| count subscriptions |
	subscriptions := [ SystemAnnouncer uniqueInstance subscriptions subscriptions asArray ]
		                 on: Exception
		                 do: [ :e | #(  ) ].
	count := 0.
	subscriptions do: [ :each |
			([ each subscriber isNil ]
				 on: Exception
				 do: [ :e | false ]) ifTrue: [ count := count + 1 ] ].
	^ count
]
