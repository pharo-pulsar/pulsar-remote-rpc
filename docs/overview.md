# Overview

Pulsar Remote RPC is a Pharo 14 library for persistent, bidirectional
communication between two Pharo images. Ordinary Smalltalk messages reach
objects living in the other image through proxies; application objects and
blocks travel by reference, small values travel by copy, and references are
released automatically when they become unreachable.

Both images must speak the same wire protocol. This release uses
**wire version 5** — update both images together.

## Hello, remote

In the target image:

```smalltalk
server := PRCServer new.
server startOnPort: 9000.
```

In the client image:

```smalltalk
remote := PRCConnection
    connectTo: '127.0.0.1' port: 9000
    dispatcher: PRCDispatcher new.

collection := ((remote environment at: #OrderedCollection) new)
    add: 42; yourself.
collection size. "1"

remote close.
```

No service installation is needed for this: the target's `Smalltalk` globals
are the bootstrap root and every message on a proxy becomes an
`Object.invoke` call.

## Pages

| Page | What it covers |
| --- | --- |
| [Getting started](getting-started.md) | Load, first connection, first round trip, closing sessions |
| [Using proxies](using-proxies.md) | What is proxied and what stays local, identity, reserved selectors, explicit reference management |
| [Transfer policy](transfer-policy.md) | Which values are copied and which travel by reference, blocks and callbacks |
| [Services](services.md) | Collection paging, class/method catalogs, guarded method editing, change notifications, remote tests, live test-failure inspection |
| [Reference lifetime](reference-lifetime.md) | How objects stay alive on the other image, automatic cleanup, explicit release, what is not collected |
| [Errors and concurrency](errors-and-concurrency.md) | `PRCRemoteError` codes, lanes and overload, timeouts and cancellation, diagnostics |

## Current limits at a glance

- Loopback listener only; no authentication or transport security.
- Automatic reference reclamation, not a distributed cycle collector:
  cycles that span both images need explicit cleanup
  (see [Reference lifetime](reference-lifetime.md)).
- Blocks execute in their owning image; code migration, cross-image
  non-local returns (`^`) and cross-image stack unwinding are out of scope
  (see [Transfer policy](transfer-policy.md)).
- The remote test-failure inspector can pause, page and inspect a failing
  test, but stepping is not implemented yet
  (see [Services](services.md)).
