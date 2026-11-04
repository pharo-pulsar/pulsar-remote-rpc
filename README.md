# Pulsar Remote — object proxies and bounded RPC execution (v25)

Persistent, bidirectional communication between two Pharo 14 images. Ordinary Smalltalk messages reach remote objects through canonical proxies. Application objects and blocks travel by reference, supported small values travel by copy, and collected references are released in batches. Existing catalog, editing, testing, and live failure-inspection services remain available during migration.

## Load

In Pharo, from this repository:

```smalltalk
Metacello new
    baseline: 'PulsarRemoteRPC';
    repository: 'tonel:///absolute/path/to/pulsar-remote-rpc/src';
    load: 'tests'.
```

## Ordinary objects

In the target image:

```smalltalk
server := PRCServer new.
server startOnPort: 9000.
```

In Pulsar's image:

```smalltalk
remote := PRCConnection
    connectTo: '127.0.0.1' port: 9000
    dispatcher: PRCDispatcher new.
globals := remote environment.
collectionClass := globals at: #OrderedCollection.
collection := collectionClass new.
collection add: 42.
collection size. "1"
collection class == collectionClass. "true"
collectionClass == (globals at: #OrderedCollection). "true"
(collectionClass >> #add:) sourceCode.
```

No catalog service is needed for this workflow. The target globals are the bootstrap root; `Object.invoke` remains the generic message primitive. Both ends can initiate requests and handle callbacks. Handlers execute outside the reader process, so a callback can send another message to the target.

Each reachable remote reference has one canonical proxy per receiving connection. The cache is weak: the connection does not keep every proxy alive. `==`, `~~`, `identityHash`, `basicIdentityHash`, nil-control messages, and VM error handling remain local. `class`, `yourself`, `=`, `hash`, printing, and ordinary reflection address the target. All inherited selectors have an explicit policy checked by the tests.

Proxy management is on the connection, so target messages such as `connection`, `reference`, `metadata`, `release`, and `send:withArguments:timeoutMilliseconds:` retain their normal meaning:

```smalltalk
descriptor := remote referenceFor: collection.
descriptor metadata at: 'className'.
remote invoke: collection selector: #size arguments: #() timeoutMilliseconds: 3000.
"Explicit revocation only, if required:"
remote release: collection timeoutMilliseconds: 3000.
```

The proxy's `prc`-prefixed methods are reserved implementation selectors. Use `invoke:selector:arguments:timeoutMilliseconds:` to address a target selector that collides with one of them. `PRCRemoteObject isProxy: value` tests the local representation without making a remote call.

## Transfer policy and blocks

The same policy applies to every ordinary message argument and result:

| Value | Transfer |
| --- | --- |
| `nil`, booleans, supported floats, integers in MessagePack's signed/unsigned 64-bit range | Copy |
| Symbols and Unicode Characters | Copy, preserving their Pharo type |
| Strings and exact `ByteArray` instances up to 256 KiB | Copy |
| Collections, dictionaries, classes, compiled methods, blocks, larger values, other objects | One reference |
| A reference returning to its owner | The original object, preserving local identity |

A copied mutable value is a separate value in the receiver. A user array is an application object; the invocation's argument array is a structural envelope. Receiving a large collection does not eagerly export every element. Compiled methods travel by reference even though Pharo implements them as subclasses of `ByteArray`.

A block passed by reference executes in its owning image:

```smalltalk
seen := OrderedCollection new.
collection do: [ :each | seen add: each ].
```

The target iterates; each callback executes in the client and can send messages back to target objects. A block returned by the target similarly answers `value:` through its proxy. These callbacks run in RPC handler processes: UI changes must be marshalled to the UI process. Remote code migration, distributed non-local returns (`^`), and cross-image exception unwinding are outside this version.

A local class and a target class are distinct objects. Resolve a target class through `globals` before passing it to target reflection. Proxy forwarding also cannot substitute a local VM-layout object for a primitive that requires a physical local array, method, or class. Pulsar presenter integration remains a subsequent milestone.

## Optional RPC services and explicit references

The existing APIs remain available:

```smalltalk
PRCClassCatalogService installOn: server dispatcher.
PRCMethodCatalogService installOn: server dispatcher.
PRCMethodChangeService installOn: server dispatcher.
PRCTestService installOn: server dispatcher.
PRCDebugService installOn: server dispatcher.
server dispatcher register: 'ping' do: [ :ignored | 'pong' ].
remote call: 'ping' with: nil timeoutMilliseconds: 3000.
```

Raw registered handlers keep their structural arrays/maps and explicit object-transfer contract. `session export: object` returns a `PRCReference`, and `remote proxyFor: descriptor` obtains its canonical proxy. Foreign references in raw RPC results remain descriptors; ordinary object arguments and results become proxies automatically. Explicit `export:` creates a hold even before transmission; code that exports a reference and never sends it must release it or close the session.

References contain `$prc`, session, owner, ID, metadata, and publication generation. This is wire version **5**: update both images together; version 4 peers are rejected. Session and owner checks protect reference correctness. The listener remains on loopback; security hardening is outside this version's scope.

## Collections

An ordinary object invocation still returns an array as **one** remote reference. Wrap that reference for indexed access:

```smalltalk
reference := remote call: 'largeArray' with: nil timeoutMilliseconds: 3000.
collection := remote collectionFor: reference.
collection size. "One remote call"
collection at: 2500. "Fetches only one element"
page := collection pageFrom: 1 count: 128.
page at: 'items'. "Copied values or proxies for this page only"
page at: 'next'. "Index of the next unread element"
page at: 'done'.
collection pageSize: 64.
collection do: [ :item | item printString ]. "Pages through the collection"
collection release.
```

`Collection.page` uses **1-based indexes**, caps each page at 128 items and 256 KiB of encoded item data, and reports the actual `next` index, `size`, and `done`. A request may return fewer items than requested to respect the byte limit. `at:` fetches one item; `do:` fetches bounded pages without retaining a page cache. Scalar items travel by copy, except an individual value too large for a page becomes a session-scoped reference. Other objects become references only when their page is read. An element proxy that escapes a page has its own reference lifetime and remains usable after the collection handle is released.

Pages read the **current** `SequenceableCollection`. Iteration fixes the initial size but does not freeze membership; concurrent mutation can change results or invalidate an index. An explicit snapshot operation can be added when a caller needs stable iteration. Reading every object still takes O(n) total work, while receiving the collection or reading a few indexes does not create O(n) element handles.

## Class catalog

Install `PRCClassCatalogService` explicitly on the headless server's dispatcher, as in the example above. Opening a catalog captures sorted class names as one array and exports it as one session-scoped reference:

```smalltalk
names := remote collectionFor:
    (remote call: 'Classes.open' with: nil timeoutMilliseconds: 3000).
names pageFrom: 1 count: 128. "Strings copied by value; no class handles"
names do: [ :name | Transcript show: name; cr ].
names release.

packages := remote collectionFor:
    (remote call: 'Packages.open' with: nil timeoutMilliseconds: 3000).
packages pageFrom: 1 count: 128. "Sorted names of packages containing classes"
packages release.

packageClasses := remote collectionFor: (remote call: 'Classes.open' with:
    (Dictionary newFrom: { 'package' -> 'Collections-Strings' })
    timeoutMilliseconds: 3000).
packageClasses pageFrom: 1 count: 128. "Only classes in this package"
packageClasses release.

classReference := remote call: 'Classes.resolve' with: 'Object' timeoutMilliseconds: 3000.
classProxy := remote proxyFor: classReference.
classProxy name. "#Object"
remote release: classProxy timeoutMilliseconds: 3000.
```

`Classes.details` takes a resolved class reference and copies its current metadata in one map, with no additional remote handles:

```smalltalk
classReference := remote call: 'Classes.resolve' with: 'Object' timeoutMilliseconds: 3000.
details := remote call: 'Classes.details' with: classReference timeoutMilliseconds: 3000.
details at: 'superclass'. "Superclass name, or nil for a root class"
details at: 'package'. "Package name"
details at: 'instanceVariables'. "Direct instance variable names"
remote release: classReference timeoutMilliseconds: 3000.
```

The result also includes `name`, `classInstanceVariables`, and `classVariables`. Variable lists contain names declared directly by the class or its metaclass, without inherited variables. Names are strings. Details describe the class when requested; they are copied values, so subsequent class changes do not change an earlier result. An invalid or expired class reference produces a call error.

Read the current class comment by copy with `Classes.comment`:

```smalltalk
classReference := remote call: 'Classes.resolve' with: 'Object' timeoutMilliseconds: 3000.
comment := remote call: 'Classes.comment' with: classReference timeoutMilliseconds: 3000.
remote release: classReference timeoutMilliseconds: 3000.
```

The result is a string or nil when the class has no comment. It creates no new remote handle and reflects the comment at request time. An invalid or expired class reference produces a call error.

Navigate downward from a resolved class using a paged snapshot of its direct subclasses:

```smalltalk
classReference := remote call: 'Classes.resolve' with: 'Object' timeoutMilliseconds: 3000.
subclasses := remote collectionFor:
    (remote call: 'Classes.subclasses' with: classReference timeoutMilliseconds: 3000).
subclasses do: [ :name | Transcript show: name; cr ].
subclasses release.
remote release: classReference timeoutMilliseconds: 3000.
```

`Classes.subclasses` returns sorted names of immediate subclasses among the current ordinary classes, without creating a reference per class. It freezes the list for that opening; a subsequent opening sees later hierarchy changes. A class with no direct subclasses yields an empty snapshot. An invalid or expired class reference produces a call error.

`Packages.open` derives sorted, distinct package names from the current ordinary classes; packages with no classes are omitted. `Classes.open` accepts an optional dictionary containing a `package` string; an unknown name gives an empty snapshot, and an empty or non-string name gives a call error. Calling with nil retains the full catalog. Both operations take O(n) work in the owner image to enumerate ordinary classes, but each exports only one snapshot handle regardless of catalog size. Each page sends only requested names. The array freezes membership and order for that opening, even if the image's class set changes afterward. `Classes.resolve` looks up the current class set by exact name and exports that class as its own session-scoped handle; a removed class or an invalid name yields a call error. A catalog and resolved class have independent lifetimes. The catalog is an optional batching and snapshot service; ordinary class access uses the object model.

## Method catalog

With `PRCMethodCatalogService` installed on the headless dispatcher, open a selector snapshot for a resolved class:

```smalltalk
classReference := remote call: 'Classes.resolve' with: 'Object' timeoutMilliseconds: 3000.
instanceMethods := remote collectionFor: (remote call: 'Methods.open' with:
    (Dictionary newFrom: { 'class' -> classReference. 'side' -> 'instance' })
    timeoutMilliseconds: 3000).
instanceMethods pageFrom: 1 count: 128. "Sorted selector strings"
instanceMethods release.

classMethods := remote collectionFor: (remote call: 'Methods.open' with:
    (Dictionary newFrom: { 'class' -> classReference. 'side' -> 'class' })
    timeoutMilliseconds: 3000).
classMethods release.

protocols := remote collectionFor: (remote call: 'Methods.protocols' with:
    (Dictionary newFrom: { 'class' -> classReference. 'side' -> 'instance' })
    timeoutMilliseconds: 3000).
protocols pageFrom: 1 count: 128. "Sorted protocol name strings"
protocols release.

filteredMethods := remote collectionFor: (remote call: 'Methods.open' with:
    (Dictionary newFrom: { 'class' -> classReference. 'side' -> 'instance'.
        'protocol' -> 'accessing' }) timeoutMilliseconds: 3000).
filteredMethods pageFrom: 1 count: 128. "Direct selectors in accessing"
filteredMethods release.
```

The two sides list methods defined **directly** on the class or its metaclass, without inherited methods. `Methods.protocols` lists direct protocol names on the chosen side. `Methods.open` accepts an optional `protocol` string to list only direct selectors in that protocol; omitting it keeps the full flat list. An unknown protocol yields an empty snapshot; an empty or non-string protocol produces a call error. Each opening snapshots and sorts names into one session-scoped array; paging copies strings and creates no method handles. Changes to methods or their protocols after opening do not affect that snapshot. The class handle and each snapshot have independent reference lifetimes. Passing a non-class value, missing class, or unknown side produces a call error.

Read the current source of one selected method using the same class reference:

```smalltalk
source := remote call: 'Methods.source' with: (Dictionary newFrom: {
    'class' -> classReference.
    'side' -> 'instance'.
    'selector' -> 'yourMethod:' }) timeoutMilliseconds: 3000.
remote release: classReference timeoutMilliseconds: 3000.
```

`Methods.source` returns a string by copy; it creates no method handle. The selector must be defined directly on the specified side. Missing, inherited, or invalid selectors produce a call error. A selector snapshot does not freeze method bodies: if a method changes after listing, source retrieval returns its **current** source. The existing 1 MiB frame limit applies; an oversized source returns a result-encoding error rather than a partial string.

## Edit an existing method

`Methods.read` returns the current source with a SHA-256 revision token. Submit that token when compiling, so a changed source produces a conflict instead of silently replacing a newer edit:

```smalltalk
classReference := remote call: 'Classes.resolve' with: 'YourClass' timeoutMilliseconds: 3000.
request := Dictionary newFrom: {
    'class' -> classReference. 'side' -> 'instance'. 'selector' -> 'yourMethod:' }.
read := remote call: 'Methods.read' with: request timeoutMilliseconds: 3000.
request at: 'source' put: 'yourMethod: value ^ value + 1'.
request at: 'expectedRevision' put: (read at: 'revision').
result := remote call: 'Methods.compile' with: request timeoutMilliseconds: 3000.
result at: 'ok'. "true on success"
result at: 'revision'. "Revision of the installed source"
remote release: classReference timeoutMilliseconds: 3000.
```

`Methods.compile` changes only an existing method defined directly on the selected side. It parses first, requires the selector to remain the same, and preserves the method protocol. Syntax errors, selector mismatch, compiler errors, and stale revisions return `{'ok' -> false. 'code' -> 'SyntaxError' / 'SelectorMismatch' / 'CompileError' / 'Conflict'. 'message' -> '...'}`. Invalid class references or arguments still produce a call error. A successful response returns the installed source revision. The source token detects changed **text**; recompiling the same text does not change the token. Concurrent `Methods.compile` calls through one installed service are serialized, but local edits and other invocation paths do not share that lock, so this is not yet an image-wide transactional edit guarantee. Renames, deletions, and compilation diagnostics with source ranges remain future slices.

## Create a method

```smalltalk
classReference := remote call: 'Classes.resolve' with: 'YourClass' timeoutMilliseconds: 3000.
result := remote call: 'Methods.create' with: (Dictionary newFrom: {
    'class' -> classReference.
    'side' -> 'instance'.
    'source' -> 'newMethod ^ 42'.
    'protocol' -> 'examples' }) timeoutMilliseconds: 3000.
result at: 'ok'. "true"
result at: 'selector'. "'newMethod'"
result at: 'revision'. "Revision of the installed source"
remote release: classReference timeoutMilliseconds: 3000.
```

`Methods.create` parses the selector from the source, requires a nonempty protocol name, and rejects a selector already defined directly on that side with `AlreadyExists`. It returns `SyntaxError` or `CompileError` without reporting success when compilation fails. Instance and class sides are supported. It shares the service's compile lock with `Methods.compile`, so concurrent calls through that service cannot both create the same selector. An inherited method can intentionally be overridden because the duplicate check concerns direct definitions. Local edits and other invocation paths do not share this lock. Renaming remains a separate future operation.

## Remove an existing method

```smalltalk
classReference := remote call: 'Classes.resolve' with: 'YourClass' timeoutMilliseconds: 3000.
request := Dictionary newFrom: {
    'class' -> classReference. 'side' -> 'instance'. 'selector' -> 'methodToRemove' }.
read := remote call: 'Methods.read' with: request timeoutMilliseconds: 3000.
request at: 'expectedRevision' put: (read at: 'revision').
result := remote call: 'Methods.remove' with: request timeoutMilliseconds: 3000.
result at: 'ok'. "true"
remote release: classReference timeoutMilliseconds: 3000.
```

The revision check rejects a stale source with `{'ok' -> false. 'code' -> 'Conflict'. 'message' -> '...'}`. A removal error returns `RemoveError`; invalid arguments, missing methods, and inherited selectors produce a call error. Successful removal returns the selector and produces the normal `Methods.changed` event with `change` equal to `removed`. The operation shares the service's compile lock with create and edit, but local edits and other invocation paths remain outside that lock.

## Method change notifications

Install `PRCMethodChangeService` on the headless dispatcher. Register the client handler before subscribing:

```smalltalk
dispatcher register: 'Methods.changed' do: [ :event |
    "Refresh the affected method list or source in Pulsar."
    Transcript show: (event at: 'className'); cr ].
remote call: 'Methods.subscribe' with: nil timeoutMilliseconds: 3000.
"Later:"
remote call: 'Methods.unsubscribe' with: nil timeoutMilliseconds: 3000.
```

Events contain `className`, `side` (`instance` or `class`), `selector`, and `change` (`added`, `modified`, or `removed`). Pharo's system announcements drive them, so they include local edits in the headless image as well as edits made through this RPC service. A client receives events only after subscribing; repeated subscribe and unsubscribe calls are idempotent. Closing the connection removes its subscription, and the service stops listening to the image when its last client leaves. The event carries no method source: reopen a selector snapshot or read the method when needed. Notifications have no acknowledgement, replay, or ordering guarantee relative to a concurrent request; after reconnecting, subscribe again and refresh the visible state.

## Run tests

Install `PRCTestService` explicitly on the headless dispatcher. Register a progress handler on the controlling image before running a SUnit `TestCase` subclass or one named test:

```smalltalk
dispatcher register: 'Tests.progress' do: [ :event |
    Transcript show: (event at: 'selector'), ': ', (event at: 'status'); cr ].
result := remote call: 'Tests.run' with: (Dictionary newFrom: {
    'class' -> 'YourTestClass'. 'selector' -> 'testSomething'.
    'runId' -> 'pulsar-test-1' })
    timeoutMilliseconds: 30000.
result at: 'passed'.
```

Omit `selector` to run the entire class suite. The copied result contains `runId`, `class`, `run`, `passed`, `skipped`, `failures`, and `errors`; the last two are sorted selector-name arrays. An optional nonempty string `runId` lets the caller correlate notifications before the final response; if omitted, the server generates one and returns it. Each finished test sends `Tests.progress` with `runId`, `class`, `selector`, `completed`, `total`, and `status` (`passed`, `failed`, `error`, `skipped`, `expectedFailure`, or `unexpectedPass`). The suite still runs under SUnit's normal setup and teardown. Notifications are best-effort and may arrive at the client after the final response; use the final result as authoritative. Unknown classes, non-test classes, invalid arguments, and unknown test selectors produce a call error. No test objects are exported. Tests execute in the headless image and may change it; install this service only when that ability is intended. The call waits for completion, so the client must choose a timeout long enough for the selected tests. RPC cancellation can remove a queued run, but it does not interrupt a suite already executing.

## Live test failure capture and stack inspection (M6.1)

Install `PRCDebugService` explicitly on the headless dispatcher and register handlers on the controlling image:

```smalltalk
dispatcher register: 'Debug.stopped' do: [ :event |
    "event includes runId, stopId, class, selector, reason, and message."
    Transcript show: (event at: 'message'); cr ].
dispatcher register: 'Debug.completed' do: [ :event |
    "The selected test finished after the stop was released."
    Transcript show: (event at: 'errors') printString; cr ].
started := remote call: 'Debug.startTest' with: (Dictionary newFrom: {
    'class' -> 'YourTestClass'. 'selector' -> 'testSomething' })
    timeoutMilliseconds: 3000.
"After receiving Debug.stopped:"
stack := remote call: 'Debug.stack' with: (Dictionary newFrom: {
    'stopId' -> stopId. 'start' -> 1. 'count' -> 16 })
    timeoutMilliseconds: 3000.
stack at: 'items'. "Copied frame summaries, top frame first"
"Fetch another page from (stack at: 'next') unless (stack at: 'done')."
frameIndex := ((stack at: 'items') first) at: 'index'.
frame := remote call: 'Debug.frame' with: (Dictionary newFrom: {
    'stopId' -> stopId. 'index' -> frameIndex })
    timeoutMilliseconds: 3000.
frame at: 'receiver'. "Copied scalar or session-scoped PRCReference"
frame at: 'arguments'.
frame at: 'temporaries'.
remote call: 'Debug.release' with: stopId timeoutMilliseconds: 3000.
```

`Debug.startTest` returns a `runId` immediately and runs exactly one selected SUnit test in a background process. A failure or error sends `Debug.stopped` **before SUnit unwinds the signaling context**. The service retains that context in a session-owned stop. `Debug.stack` reads that live stack only for the owning session; it takes a `stopId`, a 1-based `start`, and a positive `count`. Each response contains `stopId`, `start`, `items`, `next`, `done`, and `truncated`. At most 32 frames travel per page, and inspection stops after frame 512; `truncated` is true if more frames exist. A page past the last frame is empty with `done` true. After release, timeout, or disconnect, the stop ID cannot be used for further inspection.

Each stack frame is a copied dictionary with its 1-based `index`, `class`, `side` (`instance` or `class`), `selector`, `block` (whether this is a block context), `pc`, `sourceStart`, `sourceEnd`, and `line`. The source span uses 1-based inclusive character offsets into that compiled method's source; `line` is 1-based. For a captured exception, the span points to the executed send that led to the stop, while `pc` reports the context's current program counter. Source fields are nil when a source location cannot be resolved.

`Debug.frame` takes a live `stopId` and a 1-based frame `index` from `Debug.stack` (at most 512). Its copied response has `stopId`, `index`, `receiver`, `arguments`, `temporaries`, and `variablesTruncated`. Each argument has `index`, `name`, and `value`; each temporary has `name`, `scope`, `available`, and `value`. The scope is `local` for this frame, `enclosing` for an outer lexical binding visible in a block, or `visible` when the block's scope cannot be distinguished. If names cannot be resolved, temporaries fall back to numbered `slot` entries; `available: false` means a named or numbered value could not be read. At most 128 temporaries are returned. Small values travel by copy, while objects and values larger than 4 KiB become session-scoped `PRCReference`s; large sequenceable values can use the existing `Collection.page` service. The caller can release those references explicitly, and disconnect clears them. Releasing the debug stop makes `Debug.frame` invalid, but it does not automatically revoke references already returned for inspected values; their normal GC and release rules apply. The `Context` itself is never exported.

`Debug.release` lets SUnit finish handling the exception, so it records a failure or error and then sends `Debug.completed` with `runId`, `class`, `selector`, `passed`, `failures`, and `errors`. A passing test sends only `Debug.completed`. Stops are released automatically after 60 seconds or on disconnect. A paused test holds SUnit's suite execution until released; another test run in the image may wait for it. `Debug.release` does not continue normal execution past the exception. Use `Tests.run` for ordinary test runs.

## Lifetime

- The owner retains each exported object strongly while the peer holds a reachable proxy or bare reference. Canonical proxies and received descriptors are observed weakly.
- After the peer GC clears its last reference, background maintenance sends `Object.drop` batches of at most **1,000** `(ID, publication generation)` pairs. No network work runs inside GC. The default polling interval is at most 500 ms; actual memory reclamation also depends on each image's GC.
- Each publication advances a generation. A drop for an older generation cannot revoke a more recently published reference. Unacknowledged stale drops can be retried until a newer publication is observed or its failed encoding is rolled back.
- Requests and notifications resolve owner references on the reader before later drops can overtake them. The decoded parameters retain objects for their running handler. Late responses are decoded even after timeout so their unused exports can be released.
- Automatic exports from a message that fails encoding are rolled back. A socket write failure closes the session and drops its holds.
- Default retention has **no per-object expiry**, so a long image pause does not invalidate a reachable proxy. Legacy `leaseMilliseconds:` opt-in remains available, including its expiry behavior and batched renewal.
- Closing either connection or stopping the server clears that session's exports. Restarting creates a new session; old proxies cannot be reused. Removing an export only removes the communication layer's hold; objects still used by the target application remain alive.
- `remote release: proxyOrReference timeoutMilliseconds: 3000` is explicit revocation of every alias, rather than routine disposal of one tool view. A view normally drops its own references and lets automatic cleanup apply. A paging view retains the same canonical proxy as other users.

`remote flushCollectedReferences` performs the background release step immediately and waits for acknowledgements. It is useful for diagnostics and tests; application code normally does not need it.

### Callback cycles and resources

This is automatic reference reclamation, **not a tracing distributed collector**. A target object retaining a callback that captures its target proxy can form an unreachable cycle across both images. Such cycles require explicit cancellation of the retained callback or a future distributed cycle collector. No lifetime guarantee is claimed for arbitrary cross-image cycles.

Subscriptions and debugging resources have an explicit owner and disposal policy. Unsubscribe retained callbacks when their owner closes. The existing method subscription service removes registrations on unsubscribe/disconnect; captured debug stops settle on release, timeout, or disconnect. Releasing ordinary references alone does not decide whether a suspended process should resume or terminate.

## M7 — reliability and performance

Each connection now executes incoming calls in bounded lanes: four interactive workers, one bulk worker, a shared queue of at most 64 requests/notifications, and at most eight admitted nested handlers. `Tests.run`, `Debug.startTest`, `Classes.open`, `Packages.open`, `Methods.open`, and `Methods.protocols` use the bulk lane by default; ordinary proxy sends and other named operations use interactive. For custom slow operations, choose the bulk lane explicitly:

```smalltalk
result := remote call: 'mySlowOperation' with: parameters
    timeoutMilliseconds: 30000 lane: 'bulk'.
pending := remote request: 'mySlowOperation' with: parameters lane: 'bulk'.
```

The reader decodes references before admission so a later drop cannot invalidate an in-flight receiver. A full queue answers a request with a structured `PRCRemoteError` whose `code` is `'Overloaded'`; a notification has no reply and may be dropped. Callbacks generated by a handler carry its nesting depth and bypass the ordinary queues, up to the nested limit. Excess depth answers `'CallbackDepth'`; a full nested lane answers `'Overloaded'`. These errors unwind the callback chain instead of waiting on an occupied fixed worker pool. The local caller can inspect `PRCRemoteError>>code` and `messageText`.

A timeout on `call:with:timeoutMilliseconds:` sends a cancellation for the peer request. For an asynchronous call, `remote cancelRequest: pending` fails the local pending call and sends the same cancellation. Queued work is removed. A handler already running is **not** interrupted; its eventual answer is suppressed when cancellation arrives in time. If a reply races with cancellation, the reader still decodes it, allowing unused exported references to be reclaimed. Cancellation of an RPC request does not stop a running SUnit test or settle a live debugger stop; those resources retain their own lifecycle.

Use `remote diagnostics` for the local session and `remote call: 'RPC.diagnostics' with: nil timeoutMilliseconds: 3000` for the peer. The snapshot reports active and queued counts by lane, limits, queue high-water mark, rejected/canceled/completed jobs, pending calls, and exported objects. The server accepts at most 16 connections including unfinished handshakes by default. Before starting, configure `server maxSessions: anInteger` or `server handlersInteractive: 4 bulk: 1 queued: 64 nested: 8`. Existing sessions keep their limits.

The frame writer now sends the length prefix and MessagePack payload together. This avoids TCP delayed-ACK latency caused by two small writes. The independent-image benchmark is reproducible with:

```bash
./scripts/benchmark.sh /absolute/path/to/pharo /absolute/path/to/Pharo.image
```

On the Pharo 14 build used for verification, 500 sequential 1 KiB echoes took 57–76 ms after the frame change (6,579–8,772 calls/s); the same scheduler with separate header/payload writes took 44,296 ms (11 calls/s). Twenty batches of 32 concurrent echoes took 885–901 ms for 640 calls (710–723 calls/s). An interactive echo completed within the benchmark clock's 1 ms resolution while a 500 ms bulk operation was running. These are local measurements, not portable targets. The concurrency benchmark includes the cost of sending and waiting on 640 Pharo requests.

## Verification

Run the SUnit suite on a clean image:

```bash
./scripts/run-tests.sh /absolute/path/to/pharo /absolute/path/to/Pharo.image
```

The 79-test SUnit suite covers wire round trips, concurrent requests, bounded scheduling, bulk/interactive isolation, queue overload and cancellation, callback reentrancy and depth limits, session caps, session ownership, remote sends and leases, bounded pages, scalar iteration, large values, element lifetime, package and class catalog snapshots and expiry, class metadata, comments, and subclass navigation, protocol discovery and filtering, source reads, guarded compilation, creation, removal, change notifications, remote test and debug service validation, and cleanup. To exercise two **independent** headless images:

```bash
./scripts/two-image-smoke.sh /absolute/path/to/pharo /absolute/path/to/Pharo.image
```

The script stages the image with its `.sources` file and runs independent server/client VMs. It checks abrupt client VM exit, ordinary object sends, canonical identity, typed values, reentrant block callbacks, source navigation, and automatic reference cleanup. It then exercises the existing RPC workflow: renewal, lazy access to 5,000 objects, package and class catalogs, subclass navigation, class details and comments, protocol discovery and filtering, source reads, edit and create cycles, guarded method removal, test results and per-test progress including failure and error classification, and notifications for local and remote changes, then removes the copies afterward. It also verifies a live debug stop, paginated stack and source location, block and method frame values, a paged 300 KB temporary, reference cleanup, session ownership and invalidation, explicit release, completion, and automatic release on disconnect or timeout. The full M6 workflow browses package, class, protocol, and method; reads the source and revision; creates a dependent test; edits the method with a revision check; observes the test change from pass to failure; restores the original source; observes a pass; and removes the temporary test.

## Milestones 6 and 6.1

**M6 — Headless image services: complete for the agreed development workflow.** The controlling image can browse packages, classes, protocols, and methods; read and change method source with revision checks; receive method changes; and run SUnit tests with results and progress. The independent two-image workflow above verifies those operations together. Class comments are currently read-only; class structure edits and general evaluation remain outside this milestone.

**M6.1 — Remote debugging: in progress.** This milestone was introduced after the original M6/M7 plan. M7 can be verified independently while debugger stepping remains to do. The implementation proceeds in reviewable slices:

1. Capture an opted-in test failure or unhandled exception *before its context unwinds*, and provide an explicit pause or breakpoint path for normal execution. Create a session-owned debug handle and define when the process is suspended. The first slice now captures a selected test failure or error with a bounded, session-owned stop and release. General unhandled exceptions and explicit pause/breakpoint entry remain to do. Ordinary `Tests.run` reports failures after SUnit has handled them, so its result alone cannot provide a live stack.
2. Expose bounded stack summaries, frame source locations, and inspection of receiver, arguments, and temporaries. `Debug.stack` supplies paginated summaries and source spans; `Debug.frame` now inspects receiver, arguments, local temporaries, and visible outer bindings for live test stops. Large or non-value objects use the existing reference and paging model. This part of the milestone is implemented for captured test exceptions.
3. Add explicit control of the suspended process: **step into**, **step over**, **step through** (Pharo's distinct debugger action), **step out**, resume/continue, restart a frame where supported, and terminate. Each step must report the next stop with an updated stack and source position. Commands must reject stale frames and enforce one controlling session; disconnect and expiry must release handles and settle paused processes safely.
4. Verify failure → inspect → control and pause → step into/over/through/out → resume across two independent images, including nested calls and cleanup. Connect these operations to Pulsar's debugger in the later Pulsar integration milestone.

M6.1 is complete when a failing test can be paused and inspected, a normally paused process can step into, over, through, and out with correct source positions, and either process can be resumed or terminated without leaving a paused process or retained references after disconnect. The exact wire operations, Pharo stepping semantics, and SUnit capture hook will be fixed during its first slice.

## Current limits

- Full distributed cycle collection is not implemented; retained reverse references require an explicit lifetime.
- Blocks execute in their owning image, with ordinary results; mobile code, distributed non-local returns, and distributed stack unwinding are not implemented.
- Handler execution and queued work are bounded per session, including a separate bulk lane and fast rejection for saturated nested callbacks. Running handler code is not forcibly interrupted by request cancellation.
- Generic paging is a live view without projection or a stable snapshot. Optional catalog services provide specific snapshots.
- Live test failure capture and frame inspection remain available. Actual `DebugSession` stepping, including `stepThrough`, and Pulsar tool migration are subsequent work.
- Both peers must use wire version 5. Raw RPC maps still require string keys (Symbol keys normalize to strings); ordinary application dictionaries travel by reference.
