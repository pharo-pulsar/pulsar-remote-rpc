# Reference lifetime

When you hold a proxy, the object it represents is kept alive **in the
other image**. This page explains how that hold starts, and when it ends.

## The model: strong owner hold, weak local view

- The **owning** image keeps each exported object strongly in its registry
  for as long as the peer holds a reachable proxy or bare reference.
- On the **receiving** side, proxies and descriptors are observed weakly.
  The connection caches canonical proxies but never keeps one alive.

So: keep using your proxy normally; when your image's GC collects your
last reference to it, the peer's copy becomes eligible for release.

## Automatic cleanup

After the peer GC clears the last local reference, a background process on
that image sends `Object.drop` batches — at most **1,000**
`(ID, publication generation)` pairs each — to the owner. The default
polling interval is at most 500 ms. No network work ever runs inside a GC
finalizer; actual reclamation time also depends on each image's GC.

Each publication advances a **generation**. A drop carrying an older
generation cannot revoke a newer publication of the same ID, and
unacknowledged drops can be retried safely. Requests and notifications
resolve incoming references in the reader before handlers run, so a
concurrent drop cannot invalidate an in-flight receiver; late answers to
timed-out calls are still decoded so their exports get reclaimed.

**Default retention has no per-object expiry.** A long image pause does
not invalidate a reachable proxy. The legacy opt-in
`remote leaseMilliseconds:` mode (with expiry and batched renewal) remains
available for compatibility, but you do not need it.

For diagnostics and tests you can force the background step:

```smalltalk
remote flushCollectedReferences.
```

Application code normally does not need this.

## Explicit release

```smalltalk
remote release: proxyOrReference timeoutMilliseconds: 3000.
```

This is **revocation**, not routine disposal: it marks every alias of that
ID unusable immediately. Use it for owned resources that must end now (for
example, a session-scoped snapshot handle you are done with, like the
catalog snapshots and paging views in [Services](services.md)). For an
ordinary proxy you simply drop your references and let the automatic
mechanism run. Do not call `release:` when closing a view that shares a
proxy with other callers — the canonical proxy is shared.

`release:` answers `false` if the local ID was already revoked. An
explicit `session export:` creates a hold even before transmission — if
you export something and never send it, release it or close the session.

## Session end

Closing a connection, stopping the server, or a crash/VM exit clears that
session's exports and wakes pending calls. A new connection is a new
session: old proxies and IDs are gone. Removing an export only removes the
communication layer's hold — objects still used by the target application
stay alive there.

Encoding details, for when calls fail: automatic exports belonging to a
message that fails to encode are rolled back; a socket write failure closes
the session and drops its holds.

## What is *not* collected

This is reference counting with deferred drops — **not** a tracing
distributed cycle collector.

- **Cross-image cycles**: a target object that retains a callback which
  captures its own target proxy is unreachable from either image but
  never collected. Cancel retained callbacks explicitly, or design around
  it.
- **Explicitly owned resources**: subscriptions, debug stops and similar
  resources have their own disposal rules (unsubscribe, release,
  disconnect). Dropping ordinary references does not decide whether a
  suspended process resumes or terminates.

For the counts, `remote diagnostics` (local session) and
`remote call: 'RPC.diagnostics' with: nil timeoutMilliseconds: 3000` (peer)
report exported-object counts and scheduler state
(see [Errors and concurrency](errors-and-concurrency.md)).
