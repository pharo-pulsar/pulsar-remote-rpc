# Pulsar Remote RPC (M6.1 frame inspection)

Persistent, bidirectional RPC between two Pharo 14 images. Session-scoped references support explicit remote sends, leases, bounded page reads, opt-in class and method catalogs, guarded method editing, creation and removal, and change notifications.

## Load

In Pharo, from this repository:

```smalltalk
Metacello new
    baseline: 'PulsarRemoteRPC';
    repository: 'tonel:///absolute/path/to/pulsar-remote-rpc/src';
    load: 'tests'.
```

## Use

In the headless image:

```smalltalk
server := PRCServer new.
PRCClassCatalogService installOn: server dispatcher.
PRCMethodCatalogService installOn: server dispatcher.
PRCMethodChangeService installOn: server dispatcher.
server dispatcher register: 'ping' do: [ :ignored | 'pong' ].
server startOnPort: 9000.
"Later: server stop"
```

In the controlling image:

```smalltalk
dispatcher := PRCDispatcher new.
remote := PRCConnection connectTo: '127.0.0.1' port: 9000 dispatcher: dispatcher.
remote call: 'ping' with: nil timeoutMilliseconds: 3000. "'pong'"
pending := remote request: 'ping' with: nil.
pending waitForMilliseconds: 3000.
remote close.
```

Both ends may register handlers and initiate requests. Handlers run outside the socket reader process, so a handler can call back into its caller without deadlocking the reader. A method receives one parameter value and returns one value. Register application methods explicitly; the `Object.invoke`, `Object.release`, `Object.renew`, and `Collection.page` handlers are installed on each connection.

## References

Handlers can receive the calling connection when they need to export an object:

```smalltalk
model := OrderedCollection with: 'remote'.
server dispatcher
    register: 'model' withSessionDo: [ :ignored :session | session export: model ];
    register: 'isModel' do: [ :value | value == model ].

reference := remote call: 'model' with: nil timeoutMilliseconds: 3000.
reference metadata at: 'className'. "'OrderedCollection'"
remote call: 'isModel' with: reference timeoutMilliseconds: 3000. "true"

proxy := remote proxyFor: reference.
proxy send: #add: withArguments: { 'another' } timeoutMilliseconds: 3000.
proxy send: #size withArguments: #() timeoutMilliseconds: 3000. "2"
proxy release. "true"
```

`export:` returns a `PRCReference`. The owner receives its **original object** if this reference comes back in a parameter or result. Exporting the same object twice on one connection returns the same reference identity. References may appear inside arrays and dictionaries; ordinary objects are not exported automatically. Existing `register:do:` handlers still receive just their one parameter value.

References are scoped to one live connection. Their wire representation is a reserved dictionary containing `$prc`, `session`, `owner`, `id`, and `meta`; ordinary application dictionaries cannot use `$prc` as a key. Each peer validates the session and owner before accepting a reference. `proxyFor:` accepts only references owned by the other peer.

`PRCRemoteObject>>send:withArguments:timeoutMilliseconds:` performs one explicit remote send. It returns nil, booleans, integers, floats, strings, symbols (as strings), and ByteArrays by copy. Any other object result, including an array or dictionary, is exported as one reference and wrapped in a `PRCRemoteObject`; it is not traversed or copied. Passing a proxy or reference as an argument sends its reference, and the owner resolves it to the original object. Regular registered RPC handlers retain their explicit result policy.

`release` removes the owner's strong reference and returns whether it existed. **Release invalidates every alias of that reference ID in this session**; another proxy for the same ID will fail on its next send. Re-exporting the object later creates a new ID. Closing the connection clears all remaining exports.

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

`Collection.page` uses **1-based indexes**, caps each page at 128 items and 256 KiB of encoded item data, and reports the actual `next` index, `size`, and `done`. A request may return fewer items than requested to respect the byte limit. `at:` fetches one item; `do:` fetches bounded pages without retaining a page cache. Scalar items travel by copy, except an individual value too large for a page becomes a leased reference. Other objects become references only when their page is read. An element proxy that escapes a page has its own lease and remains usable after the collection handle is released.

Pages read the **current** `SequenceableCollection`. Iteration fixes the initial size but does not freeze membership; concurrent mutation can change results or invalidate an index. An explicit snapshot operation can be added when a caller needs stable iteration. Reading every object still takes O(n) total work, while receiving the collection or reading a few indexes does not create O(n) element handles.

## Class catalog

Install `PRCClassCatalogService` explicitly on the headless server's dispatcher, as in the example above. Opening a catalog captures sorted class names as one array and exports it as one leased reference:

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
classProxy send: #name withArguments: #() timeoutMilliseconds: 3000. "'Object'"
classProxy release.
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

`Packages.open` derives sorted, distinct package names from the current ordinary classes; packages with no classes are omitted. `Classes.open` accepts an optional dictionary containing a `package` string; an unknown name gives an empty snapshot, and an empty or non-string name gives a call error. Calling with nil retains the full catalog. Both operations take O(n) work in the owner image to enumerate ordinary classes, but each exports only one snapshot handle regardless of catalog size. Each page sends only requested names. The array freezes membership and order for that opening, even if the image's class set changes afterward. `Classes.resolve` looks up the current class set by exact name and exports that class as its own leased handle; a removed class or an invalid name yields a call error. A catalog and resolved class have independent lifetimes. The catalog is an explicit service because exposing the image's class list and class objects grants powerful remote invocation capabilities.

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

The two sides list methods defined **directly** on the class or its metaclass, without inherited methods. `Methods.protocols` lists direct protocol names on the chosen side. `Methods.open` accepts an optional `protocol` string to list only direct selectors in that protocol; omitting it keeps the full flat list. An unknown protocol yields an empty snapshot; an empty or non-string protocol produces a call error. Each opening snapshots and sorts names into one leased array; paging copies strings and creates no method handles. Changes to methods or their protocols after opening do not affect that snapshot. The class handle and each snapshot have independent leases. Passing a non-class value, missing class, or unknown side produces a call error.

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

Omit `selector` to run the entire class suite. The copied result contains `runId`, `class`, `run`, `passed`, `skipped`, `failures`, and `errors`; the last two are sorted selector-name arrays. An optional nonempty string `runId` lets the caller correlate notifications before the final response; if omitted, the server generates one and returns it. Each finished test sends `Tests.progress` with `runId`, `class`, `selector`, `completed`, `total`, and `status` (`passed`, `failed`, `error`, `skipped`, `expectedFailure`, or `unexpectedPass`). The suite still runs under SUnit's normal setup and teardown. Notifications are best-effort and may arrive at the client after the final response; use the final result as authoritative. Unknown classes, non-test classes, invalid arguments, and unknown test selectors produce a call error. No test objects are exported. Tests execute in the headless image and may change it; install this service only when that ability is intended. The call waits for completion, so the client must choose a timeout long enough for the selected tests. Failure messages, stack traces, and cancellation are not part of this slice.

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
frame at: 'receiver'. "Copied scalar or leased PRCReference"
frame at: 'arguments'.
frame at: 'temporaries'.
remote call: 'Debug.release' with: stopId timeoutMilliseconds: 3000.
```

`Debug.startTest` returns a `runId` immediately and runs exactly one selected SUnit test in a background process. A failure or error sends `Debug.stopped` **before SUnit unwinds the signaling context**. The service retains that context in a session-owned stop. `Debug.stack` reads that live stack only for the owning session; it takes a `stopId`, a 1-based `start`, and a positive `count`. Each response contains `stopId`, `start`, `items`, `next`, `done`, and `truncated`. At most 32 frames travel per page, and inspection stops after frame 512; `truncated` is true if more frames exist. A page past the last frame is empty with `done` true. After release, timeout, or disconnect, the stop ID cannot be used for further inspection.

Each stack frame is a copied dictionary with its 1-based `index`, `class`, `side` (`instance` or `class`), `selector`, `block` (whether this is a block context), `pc`, `sourceStart`, `sourceEnd`, and `line`. The source span uses 1-based inclusive character offsets into that compiled method's source; `line` is 1-based. For a captured exception, the span points to the executed send that led to the stop, while `pc` reports the context's current program counter. Source fields are nil when a source location cannot be resolved.

`Debug.frame` takes a live `stopId` and a 1-based frame `index` from `Debug.stack` (at most 512). Its copied response has `stopId`, `index`, `receiver`, `arguments`, `temporaries`, and `variablesTruncated`. Each argument has `index`, `name`, and `value`; each temporary has `name`, `scope`, `available`, and `value`. The scope is `local` for this frame, `enclosing` for an outer lexical binding visible in a block, or `visible` when the block's scope cannot be distinguished. If names cannot be resolved, temporaries fall back to numbered `slot` entries; `available: false` means a named or numbered value could not be read. At most 128 temporaries are returned. Small values travel by copy, while objects and values larger than 4 KiB become session-scoped leased `PRCReference`s; large sequenceable values can use the existing `Collection.page` service. The caller can release those references explicitly, and disconnect clears them. Releasing the debug stop makes `Debug.frame` invalid, but it does not automatically revoke references already returned for inspected values; their normal lease and release rules apply. The `Context` itself is never exported.

`Debug.release` lets SUnit finish handling the exception, so it records a failure or error and then sends `Debug.completed` with `runId`, `class`, `selector`, `passed`, `failures`, and `errors`. A passing test sends only `Debug.completed`. Stops are released automatically after 60 seconds or on disconnect. A paused test holds SUnit's suite execution until released; another test run in the image may wait for it. `Debug.release` does not continue normal execution past the exception. Use `Tests.run` for ordinary test runs.

## Lifetime

- Each exported ID has a 60-second lease. Using it or exporting the same object again renews its deadline. Lookup rejects an expired ID even before the periodic sweep removes it.
- The receiving image weakly tracks every incoming `PRCReference`, including a bare reference that was never wrapped in a proxy. Every 15 seconds it deduplicates live IDs and renews them in batches of at most 1000. The owner sweeps expired IDs on the same interval.
- After GC clears the last weakly tracked reference, the client stops renewing. The owner drops its strong reference after the lease expires; collection is not immediate. Explicit release and disconnect clean up earlier. A missing renewal marks the ID stale locally and cannot revive it on the owner.
- An expired reference returned in an RPC response fails that call without closing the connection.

The defaults are intended for ordinary local use. `leaseMilliseconds:` and `maintenanceIntervalMilliseconds:` allow short, controlled test configurations. They must be configured consistently on both peers if changed. No proxy finalizer is required for correctness.

## Protocol v3

- TCP bound to IPv4 loopback only. Remote access needs authentication and a secure transport in a later milestone.
- Persistent full-duplex connection. Both peers exchange `{"kind":"hello","version":3,"endpoint":"<UUID>"}` before reading requests; the handshake has a five-second per-read timeout. The two endpoint IDs form a unique session identity.
- Each frame has a four-byte **little-endian** unsigned payload length followed by MessagePack. Maximum frame size is 1 MiB, checked before allocation.
- Request: `{"t":0,"id":2,"m":"ping","p":null}`; response: `{"t":1,"id":2,"ok":true,"r":"pong"}` or `{"t":1,"id":2,"ok":false,"e":{"code":"HandlerError","message":"..."}}`; notification: `{"t":2,"m":"event","p":...}`.
- Values: nil, booleans, signed 64-bit and unsigned 64-bit integers, Float64, UTF-8 strings, ByteArrays, arrays, maps with string keys, and explicit `PRCReference` or `PRCRemoteObject` instances. Nesting is limited to 64. Symbols become strings. Ordinary application handlers must still call `export:` for arbitrary object results.
- Multiple requests may be outstanding. Timeouts remove pending IDs; late responses are discarded. Disconnect fails all pending calls. Notifications have no response. Handlers run in separate Pharo processes. An unsupported or oversized handler result yields a `ResultEncoding` error response without dropping the session.

The MessagePack and frame classes remain value-only. Reference translation takes place at the session boundary. The handshake version remains 3; `Collection.page`, `Packages.open`, `Classes.open`, `Classes.resolve`, `Classes.details`, `Classes.comment`, `Classes.subclasses`, `Methods.protocols`, `Methods.open`, `Methods.source`, `Methods.read`, `Methods.compile`, `Methods.create`, `Methods.remove`, `Methods.subscribe`, `Methods.unsubscribe`, `Tests.run`, `Debug.startTest`, `Debug.stack`, `Debug.frame`, and `Debug.release` are additional RPC methods. `Tests.progress`, `Debug.stopped`, and `Debug.completed` are notifications. Both images need this release to use live test failure capture and frame inspection. The 1 MiB frame limit remains in place for control messages.

## Verification

Run the SUnit suite on a clean image:

```bash
./scripts/run-tests.sh /absolute/path/to/pharo /absolute/path/to/Pharo.image
```

The 46-test suite covers wire round trips, concurrent requests, callbacks, session ownership, remote sends and leases, bounded pages, scalar iteration, large values, element lifetime, package and class catalog snapshots and expiry, class metadata, comments, and subclass navigation, protocol discovery and filtering, source reads, guarded compilation, creation, removal, change notifications, remote test and debug service validation, and cleanup. To exercise two **independent** headless images:

```bash
./scripts/two-image-smoke.sh /absolute/path/to/pharo /absolute/path/to/Pharo.image
```

The script copies the image into a temporary directory, loads the package in each copy, runs a server and client on separate VMs, verifies renewal, lazy access to 5,000 objects, package and class catalogs, subclass navigation, class details and comments, protocol discovery and filtering, source reads, edit and create cycles, guarded method removal, test results and per-test progress including failure and error classification, and notifications for local and remote changes, then removes the copies afterward. It also verifies a live debug stop, paginated stack and source location, block and method frame values, a paged 300 KB temporary, reference cleanup, session ownership and invalidation, explicit release, completion, and automatic release on disconnect or timeout. The full M6 workflow browses package, class, protocol, and method; reads the source and revision; creates a dependent test; edits the method with a revision check; observes the test change from pass to failure; restores the original source; observes a pass; and removes the temporary test.

## Milestones 6 and 6.1

**M6 — Headless image services: complete for the agreed development workflow.** The controlling image can browse packages, classes, protocols, and methods; read and change method source with revision checks; receive method changes; and run SUnit tests with results and progress. The independent two-image workflow above verifies those operations together. Class comments are currently read-only; class structure edits and general evaluation remain outside this milestone.

**M6.1 — Remote debugging: in progress between M6 and M7 (reliability and performance).** The implementation proceeds in reviewable slices:

1. Capture an opted-in test failure or unhandled exception *before its context unwinds*, and provide an explicit pause or breakpoint path for normal execution. Create a session-owned debug handle and define when the process is suspended. The first slice now captures a selected test failure or error with a bounded, session-owned stop and release. General unhandled exceptions and explicit pause/breakpoint entry remain to do. Ordinary `Tests.run` reports failures after SUnit has handled them, so its result alone cannot provide a live stack.
2. Expose bounded stack summaries, frame source locations, and inspection of receiver, arguments, and temporaries. `Debug.stack` supplies paginated summaries and source spans; `Debug.frame` now inspects receiver, arguments, local temporaries, and visible outer bindings for live test stops. Large or non-value objects use the existing leased-reference and paging model. This part of the milestone is implemented for captured test exceptions.
3. Add explicit control of the suspended process: **step into**, **step over**, **step through** (Pharo's distinct debugger action), **step out**, resume/continue, restart a frame where supported, and terminate. Each step must report the next stop with an updated stack and source position. Commands must reject stale frames and enforce one controlling session; disconnect and expiry must release handles and settle paused processes safely.
4. Verify failure → inspect → control and pause → step into/over/through/out → resume across two independent images, including nested calls and cleanup. Connect these operations to Pulsar's debugger in the later Pulsar integration milestone.

M6.1 is complete when a failing test can be paused and inspected, a normally paused process can step into, over, through, and out with correct source positions, and either process can be resumed or terminated without leaving a paused process or retained references after disconnect. The exact wire operations, Pharo stepping semantics, and SUnit capture hook will be fixed during its first slice.

## Current limits

- The listener only accepts local connections and there is no authentication yet.
- A request starts a separate Pharo process. Add bounded execution/backpressure before exposing untrusted callers or very high concurrent request volume.
- MessagePack support is deliberately limited to the documented value types, and the wire version is fixed at 3.
- A lost renewal can let a still-reachable proxy expire. The client reports that ID as stale; it does not silently re-export the old object.
- `PRCRemoteObject` is an explicit send facade, not a transparent Smalltalk proxy. `doesNotUnderstand:` forwarding and local `==` identity are not implemented.
- Generic paging has no projection or stable snapshot; the class catalog provides one specific stable name snapshot.
- Invocation can call any selector on an explicitly exported object. Keep the listener on loopback; network access needs authentication and a deliberate permission model.
