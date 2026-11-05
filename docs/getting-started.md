# Getting started

This guide sets up one round trip between two Pharo images: a *target*
image that hosts objects, and a *client* image that drives them.

## Requirements

- Two Pharo images, both loaded with the same PulsarRemoteRPC version.
  The current protocol is wire version 5; a version-4 peer is rejected at
  connect time.
- The server listens on loopback only. Anything else about security is out
  of scope for this version.

## Load

From a clone of this repository, in each image:

```smalltalk
Metacello new
    baseline: 'PulsarRemoteRPC';
    repository: 'tonel:///absolute/path/to/pulsar-remote-rpc/src';
    load.
```

Use `load: 'tests'` to also load the SUnit suite, or `load: #('default'
'tests')` for both.

## Start the target

In the image you want to drive remotely — usually a headless one:

```smalltalk
server := PRCServer new.
server startOnPort: 9000.
```

`PRCServer` accepts connections on loopback. Each accepted socket gets its
own session, export table and reference lifetime. Later you can install
optional services on `server dispatcher`
(see [Services](services.md)).

## Connect from the client

```smalltalk
remote := PRCConnection
    connectTo: '127.0.0.1' port: 9000
    dispatcher: PRCDispatcher new.
```

A `PRCConnection` is a persistent, **bidirectional** session: both ends can
call the other and serve incoming requests. The dispatcher you pass holds
the handlers that the *peer* may invoke in *your* image — the same kind of
dispatcher the server has.

## First round trip

```smalltalk
globals := remote environment.
collectionClass := globals at: #OrderedCollection.
collection := collectionClass new.
collection add: 42.
collection size. "1"
collection class == collectionClass. "true"
collectionClass == (globals at: #OrderedCollection). "true"
(collectionClass >> #add:) sourceCode.
```

What happened:

- `remote environment` is a proxy for the target's global environment, the
  bootstrap root for this session. No catalog service is needed.
- `collectionClass` and `collection` are **local proxies** for objects that
  live in the target image. Every ordinary message you send them becomes an
  `Object.invoke` request there.
- Identity is stable: each reachable remote object has exactly one canonical
  proxy per connection, so `==` comparisons *between proxies* behave as you
  expect (see [Using proxies](using-proxies.md)).

## Calling named operations

Besides object messages, you can call any operation registered on the
other side's dispatcher by name:

```smalltalk
server dispatcher register: 'ping' do: [ :ignored | 'pong' ].
```

```smalltalk
remote call: 'ping' with: nil timeoutMilliseconds: 3000. "'pong'"
```

Every request carries a timeout you choose. Handlers run in their own
processes with bounded resources
(see [Errors and concurrency](errors-and-concurrency.md)).

## Closing

```smalltalk
remote close.       "client side"
server stop.        "server side"
```

Closing either end ends the session: exported objects are released and
pending calls fail. Proxies belong to a session — after closing, build a
new connection and resolve objects again; old proxies cannot be reused.

## Where to go next

- Decide what travels by value versus by reference:
  [Transfer policy](transfer-policy.md).
- Work with large remote collections without importing them:
  [Services — Paging collections](services.md#paging-collections).
- Understand when objects on the other image are actually freed:
  [Reference lifetime](reference-lifetime.md).
