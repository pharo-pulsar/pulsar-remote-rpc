# Errors and concurrency

## PRCRemoteError: errors from the other image

A failure **at the protocol level** — rejected call, overload, callback
depth, structured service failure — answers a `PRCRemoteError` in your
image:

```smalltalk
[ remote call: 'slowOperation' with: nil timeoutMilliseconds: 3000 ]
    on: PRCRemoteError do: [ :error |
        error code. "wire category, e.g. 'Overloaded'"
        error messageText ]
```

Codes you may see:

| Code | Meaning |
| --- | --- |
| `Overloaded` | The peer's queue or nested-callback lane is full |
| `CallbackDepth` | A callback chain exceeded the configured depth limit |
| `SyntaxError`, `SelectorMismatch`, `CompileError`, `Conflict`, `AlreadyExists`, `RemoveError` | Method-editing results — but note these usually come back as `{'ok'->false. ...}` maps rather than raised errors (see [Services](services.md#editing-methods--the-revision-workflow)) |

Local failures — your timeout, a socket disconnect — are ordinary local
Pharo errors (timeouts, `ConnectionReset`-style signaling), not
`PRCRemoteError`. Decide timeouts per call; a timeout unwinds your side and
sends a cancellation to the peer.

## Lanes: interactive vs bulk

Each connection executes incoming work in bounded lanes (defaults):

- **4 interactive workers** — ordinary proxy sends and named operations;
- **1 bulk worker** — long-running operations;
- a shared queue of at most **64** requests/notifications;
- at most **8** admitted nested callbacks (generated from inside handlers),
  which bypass the ordinary queues so a callback never waits behind the
  worker it is blocking.

`Tests.run`, `Debug.startTest`, `Classes.open`, `Packages.open`,
`Methods.open` and `Methods.protocols` use the bulk lane by default. For
your own slow operations, choose it explicitly:

```smalltalk
result := remote call: 'mySlowOperation' with: parameters
    timeoutMilliseconds: 30000 lane: 'bulk'.
```

Configure a connection or server before accepting work:

```smalltalk
server handlersInteractive: 4 bulk: 1 queued: 64 nested: 8.
```

When the queue is full, a request answers `PRCRemoteError` with code
`Overloaded` instead of waiting; a notification (`notify:with:`) has no
reply and may simply be dropped. Exceeding callback depth answers
`CallbackDepth`. These fail fast rather than deadlocking a fixed pool.

The server accepts at most **16** connections (including unfinished
handshakes) by default: `server maxSessions: 32.` changes it for future
sessions.

## Timeouts and cancellation

- A timeout on `call:with:timeoutMilliseconds:` fails your pending call and
  sends a cancellation for the peer's request.
- For asynchronous sends, `remote request: 'op' with: params lane: 'bulk'`
  answers a pending call you can cancel with `remote cancelRequest: pending`.
- Queued work is removed on cancellation. A handler **already running is
  not interrupted**; its eventual answer is suppressed. If a reply races
  the cancellation, the reader still decodes it so exported references in
  it are reclaimed.
- Cancelling an RPC request does not stop a running SUnit suite and does
  not settle a live debug stop — those resources keep their own lifecycle
  (see [Services](services.md)).

## Diagnostics

```smalltalk
remote diagnostics. "this session, local side"
remote call: 'RPC.diagnostics' with: nil timeoutMilliseconds: 3000. "the peer"
```

A snapshot reports active and queued counts per lane, the configured
limits, queue high-water mark, rejected / canceled / completed job counts,
pending calls (`pending`) and exported objects (`exported`).

## Practical guidance

- Put anything that can take seconds (test runs, catalog opens, large
  pages) on the bulk lane, with a generous timeout.
- Keep handlers short; long handler code holds a lane worker and, if it
  callbacks, a nested slot.
- Catch `PRCRemoteError` at UI boundaries and surface `code` — `Overloaded`
  means retry later or move to the bulk lane, `CallbackDepth` means your
  callback chain is too deep.
- After any disconnect, treat all proxies, descriptors, subscriptions,
  debug stops and paging views as dead: reconnect, re-resolve,
  re-subscribe.
