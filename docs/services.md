# Services

Beyond plain object proxies, the library ships optional target-side
services. Install them on the **server's** dispatcher, before or after
`startOnPort:`:

```smalltalk
PRCClassCatalogService installOn: server dispatcher.
PRCMethodCatalogService installOn: server dispatcher.
PRCMethodChangeService installOn: server dispatcher.
PRCTestService installOn: server dispatcher.
PRCDebugService installOn: server dispatcher.
```

Installed automatically for every connection (no action needed):
`Object.root`, `Object.invoke`, `Collection.page`, reference export and
maintenance (`Object.drop`, `Object.release`, `Object.renew`).

## Your own operations

Register named handlers on either side's dispatcher:

```smalltalk
server dispatcher register: 'ping' do: [ :ignored | 'pong' ].
```

```smalltalk
remote call: 'ping' with: nil timeoutMilliseconds: 3000. "'pong'"
```

A handler runs in its own process with decoded parameters. Use
`register:withSessionDo:` when the handler also needs its `PRCConnection`
(for example, to export objects for the calling session). Raw call
parameters and results keep their structural wire form (arrays/maps with
string keys); object transfer is explicit there — `session export: object`
answers a descriptor, and `remote proxyFor: descriptor` gives its proxy
(see [Using proxies](using-proxies.md)). A `notify:with:` send is one-way:
no pending call, no reply, handler errors are not returned.

## Paging collections

An object invocation returns an array as **one** reference. To read it
without importing it, wrap the reference in a paging view:

```smalltalk
reference := remote call: 'largeArray' with: nil timeoutMilliseconds: 3000.
collection := remote collectionFor: reference.
collection size. "one remote call"
collection at: 2500. "fetches only one element"
page := collection pageFrom: 1 count: 128.
page at: 'items'. "copied values, or proxies, for this page only"
page at: 'next'. "1-based index of the next unread element"
page at: 'done'.
collection pageSize: 64.
collection do: [ :item | item printString ]. "pages through the collection"
collection release.
```

`Collection.page` uses **1-based indexes** and caps each page at 128 items
and 256 KiB of encoded item data; a page may return fewer items than
requested. Scalar items travel by copy; an individual value too large for
a page, or any object, becomes a session-scoped reference. An element
proxy that escapes a page has its own lifetime and stays usable after the
collection handle is released.

The view reads the **current** collection: iteration fixes the initial
size but does not freeze membership, and concurrent mutation can
invalidate indexes. There is no snapshot or projection mode yet.

## Class catalog

With `PRCClassCatalogService` installed:

```smalltalk
names := remote collectionFor:
    (remote call: 'Classes.open' with: nil timeoutMilliseconds: 3000).
names pageFrom: 1 count: 128. "sorted name strings, copied; no class handles"
names release.

packages := remote collectionFor:
    (remote call: 'Packages.open' with: nil timeoutMilliseconds: 3000).

packageClasses := remote collectionFor: (remote call: 'Classes.open' with:
    (Dictionary newFrom: { 'package' -> 'Collections-Strings' })
    timeoutMilliseconds: 3000).

classReference := remote call: 'Classes.resolve' with: 'Object'
    timeoutMilliseconds: 3000.
```

- `Classes.open` / `Packages.open` snapshot sorted names into **one**
  exported array; paging copies strings, so browsing 20,000 class names
  creates no class handles. The snapshot freezes names at opening; later
  lookups see current state.
- `Classes.open` accepts an optional `package` filter (unknown package →
  empty snapshot; malformed name → call error).
- `Classes.resolve` exports one class as its own session-scoped handle.

Class metadata, comment and subclasses, all by copy:

```smalltalk
details := remote call: 'Classes.details' with: classReference
    timeoutMilliseconds: 3000.
details at: 'name'.
details at: 'superclass'. "superclass name, or nil for a root class"
details at: 'package'.
details at: 'instanceVariables'. "declared directly, as strings"
details at: 'classInstanceVariables'.
details at: 'classVariables'.

comment := remote call: 'Classes.comment' with: classReference
    timeoutMilliseconds: 3000. "string, or nil"

subclasses := remote collectionFor: (remote call: 'Classes.subclasses'
    with: classReference timeoutMilliseconds: 3000).
```

Details are copied at request time, not live. An invalid or expired class
reference produces a call error. Note that ordinary object access through
`remote environment` works without any catalog; the catalog exists for
batched snapshots.

## Method catalog

With `PRCMethodCatalogService` installed, and a resolved class reference:

```smalltalk
request := Dictionary newFrom: {
    'class' -> classReference. 'side' -> 'instance' }.

instanceMethods := remote collectionFor:
    (remote call: 'Methods.open' with: request timeoutMilliseconds: 3000).
instanceMethods pageFrom: 1 count: 128. "sorted selector strings"

protocols := remote collectionFor: (remote call: 'Methods.protocols'
    with: request timeoutMilliseconds: 3000).

filtered := remote collectionFor: (remote call: 'Methods.open' with:
    (request copy
        at: 'protocol' put: 'accessing'; yourself)
        timeoutMilliseconds: 3000).

source := remote call: 'Methods.source' with: (Dictionary newFrom: {
    'class' -> classReference. 'side' -> 'instance'.
    'selector' -> 'yourMethod:' }) timeoutMilliseconds: 3000.
```

Both sides list methods **defined directly** on the class or its
metaclass — no inherited selectors. Snapshots freeze names; `Methods.source`
always returns the **current** body (string by copy, subject to the 1 MiB
frame limit). `side` is `'instance'` or `'class'`; bad class references,
unknown sides and inherited selectors produce call errors.

## Editing methods — the revision workflow

`Methods.read` returns source **plus a SHA-256 revision token**. Submit
that token with your edit; a changed source answers a conflict instead of
clobbering the newer edit:

```smalltalk
request := Dictionary newFrom: {
    'class' -> classReference. 'side' -> 'instance'.
    'selector' -> 'yourMethod:' }.
read := remote call: 'Methods.read' with: request timeoutMilliseconds: 3000.
request at: 'source' put: 'yourMethod: value ^ value + 1'.
request at: 'expectedRevision' put: (read at: 'revision').
result := remote call: 'Methods.compile' with: request timeoutMilliseconds: 3000.
result at: 'ok'. "true"
result at: 'revision'. "revision of the installed source"
```

Failure answers are structured, not raised:

```smalltalk
{ 'ok' -> false. 'code' -> 'SyntaxError' / 'SelectorMismatch'
  / 'CompileError' / 'Conflict'. 'message' -> '...' }
```

- `Methods.compile` changes only an existing directly-defined method, keeps
  its protocol, and requires the selector to stay the same.
- `Methods.create` takes `class`, `side`, `source`, a nonempty `protocol`;
  answers the new `selector` and `revision`, or `AlreadyExists` if defined
  directly on that side (an inherited method may be overridden).
- `Methods.remove` also requires `expectedRevision`; a stale source
  answers `Conflict`, removal errors answer `RemoveError`.

The service serializes its own edits with a compile lock; local edits and
other invocation paths are outside that lock, so this is a guard, not an
image-wide transaction.

## Method change notifications

With `PRCMethodChangeService` installed on the target, register the client
handler **before** subscribing:

```smalltalk
remote dispatcher register: 'Methods.changed' do: [ :event |
    Transcript show: (event at: 'className'); cr ].
remote call: 'Methods.subscribe' with: nil timeoutMilliseconds: 3000.
"later: remote call: 'Methods.unsubscribe' with: nil timeoutMilliseconds: 3000."
```

Events carry `className`, `side`, `selector` and `change` (`added`,
`modified`, `removed`) and are driven by Pharo system announcements — they
include local edits made in the target image too. Events carry no source:
re-read the method on demand. There is no acknowledgement, replay or
ordering guarantee; after reconnecting, subscribe again and refresh
visible state. Disconnecting removes the subscription.

## Running tests remotely

With `PRCTestService` installed:

```smalltalk
remote dispatcher register: 'Tests.progress' do: [ :event |
    Transcript show: (event at: 'selector'), ': ', (event at: 'status'); cr ].
result := remote call: 'Tests.run' with: (Dictionary newFrom: {
    'class' -> 'YourTestClass'. 'selector' -> 'testSomething'.
    'runId' -> 'pulsar-test-1' }) timeoutMilliseconds: 30000.
result at: 'passed'.
```

- Omit `selector` to run the whole class; `runId` is optional (the server
  generates one) and correlates progress with your run.
- The copied result has `runId`, `class`, `run`, `passed`, `skipped`,
  `failures`, `errors` — the last two are sorted selector-name arrays, and
  they are authoritative: progress events (`completed`, `total`, `status`
  of `passed` / `failed` / `error` / `skipped` / `expectedFailure` /
  `unexpectedPass`) are best-effort and may arrive late.
- The call waits for completion, so pick a long enough timeout.
  Cancellation can remove a queued run but does **not** interrupt a suite
  already executing. Tests run in the target image and may change it.

## Live test-failure inspection (M6.1, in progress)

With `PRCDebugService` installed, you can run one test and, when it fails,
inspect its **live** stack before SUnit unwinds it:

```smalltalk
remote dispatcher register: 'Debug.stopped' do: [ :event |
    "runId, stopId, class, selector, reason, message"
    Transcript show: (event at: 'message'); cr ].
remote dispatcher register: 'Debug.completed' do: [ :event |
    Transcript show: (event at: 'errors') printString; cr ].

started := remote call: 'Debug.startTest' with: (Dictionary newFrom: {
    'class' -> 'YourTestClass'. 'selector' -> 'testSomething' })
    timeoutMilliseconds: 3000.
```

After `Debug.stopped` arrives, page the stack and inspect a frame:

```smalltalk
stack := remote call: 'Debug.stack' with: (Dictionary newFrom: {
    'stopId' -> stopId. 'start' -> 1. 'count' -> 16 })
    timeoutMilliseconds: 3000.
(stack at: 'items') first at: 'index'. "1-based frame index"
"frames also carry class, side, selector, block, pc, sourceStart,
 sourceEnd and line for the failing send"

frame := remote call: 'Debug.frame' with: (Dictionary newFrom: {
    'stopId' -> stopId. 'index' -> frameIndex }) timeoutMilliseconds: 3000.
frame at: 'receiver'. "copied scalar, or session-scoped reference"
frame at: 'arguments'. "index, name, value"
frame at: 'temporaries'. "name, scope (local/enclosing/visible), available, value"

remote call: 'Debug.release' with: stopId timeoutMilliseconds: 3000.
```

Bounds: 32 frames and 128 temporaries per response, inspection stops after
frame 512 (`truncated` tells you more exist). Values larger than 4 KiB and
non-value objects come back as session-scoped references you can page or
release. The owning session is the only one allowed to touch a stop;
release, a 60-second timeout, or disconnect frees it. `Debug.release` lets
SUnit finish handling the exception (then `Debug.completed` arrives) — it
does **not** continue execution past the failing send.

Stepping (into / over / through / out, resume, terminate) is **not
implemented yet**; use `Tests.run` for ordinary runs and this service when
you need the failure stack.
