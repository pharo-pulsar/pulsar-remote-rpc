# Using proxies

A remote object appears in your image as a **proxy** (`PRCRemoteObject`):
a local representative for one object owned by the peer image. Ordinary
messages you send to it are forwarded there.

## Descriptors and proxies

Two objects describe a remote reference:

- A **descriptor** (`PRCReference`) is the wire-level identity: session ID,
  owner endpoint, integer object ID, metadata and publication generation.
  It is not itself a proxy. Raw RPC services sometimes answer descriptors.
- A **proxy** is the usable local representative. Get one from a descriptor
  with:

```smalltalk
classRef := remote call: 'Classes.resolve' with: 'Object'
    timeoutMilliseconds: 3000.
classProxy := remote proxyFor: classRef.
classProxy name. "#Object"
```

Ordinary object arguments and results are wrapped automatically, so in the
object workflow you normally only see proxies.

## Identity: one canonical proxy per object

For each reachable remote object, a connection keeps one canonical proxy.
The cache is weak: the connection does not keep proxies alive, and when
your last reference to a proxy is collected, the peer is eventually told to
release the object (see [Reference lifetime](reference-lifetime.md)).

```smalltalk
globals := remote environment.
(globals at: #Array) == (globals at: #Array). "true: one canonical proxy"
```

When a reference returns to the image that *owns* it, decoding resolves it
to the **original object**, preserving local identity on the owner side.

## What stays local, what goes remote

The proxy inherits `ProtoObject`, so there are no accidental local
`Object` behaviors. Inherited selectors each have an explicit policy:

| Selector | Where it runs |
| --- | --- |
| `==`, `~~`, `identityHash`, `basicIdentityHash` | Local — proxy identity is stable |
| nil-control messages (`ifNil:`, `isNil`, …) | Local |
| VM identity / error-handling selectors | Local |
| `class`, `yourself`, `=`, `hash`, printing | Remote — address the target object |
| Ordinary reflection (source, `>>`, protocols, …) | Remote |
| Any other message | Remote via `Object.invoke` |

## Reserved `prc` selectors

The proxy reserves `prcConnection`, `prcReference` (and an internal
`prcInitializeOn:reference:`). Everything else — including `connection`,
`reference`, `metadata`, `release`, `class` — is forwarded to the target,
so target-side messages keep their normal meaning.

If the target selector collides with a reserved one, use the explicit
form:

```smalltalk
remote invoke: collection selector: #size arguments: #()
    timeoutMilliseconds: 3000.
```

To test the local representation without triggering a remote call:

```smalltalk
PRCRemoteObject isProxy: value.
```

## Managing references from the connection

Proxy management lives on the connection, not on the proxy:

```smalltalk
descriptor := remote referenceFor: collection.
descriptor metadata at: 'className'. "a hint, not live reflection"
remote release: collection timeoutMilliseconds: 3000.
```

`release:timeoutMilliseconds:` is **explicit revocation**: it marks every
local alias of that ID unusable in both images, immediately. Use it for
owned resources whose lifetime must end now. Do *not* use it just because
you closed a tool view — views normally drop their local references and
let automatic cleanup apply. A second release of an already-revoked local
ID answers `false`.

Metadata copied into a descriptor (for example `className`) is only a
hint captured at export time; it does not track the target object.

## Session scope

Proxies and descriptors are valid only for the session that produced them.
`remote close` (or a disconnect, or stopping the server) clears that
session's exports and wakes pending calls. Reconnect and re-resolve; old
handles never work again.
