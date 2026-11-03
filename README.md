# Pulsar Remote RPC (session and reference foundation)

Persistent, bidirectional RPC between two Pharo 14 images. This release adds explicit, session-scoped references above the value-only MessagePack codec. A reference is not yet a proxy: remote message sends, leases, and collection paging are later milestones.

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

Both ends may register handlers and initiate requests. Handlers run outside the socket reader process, so a handler can call back into its caller without deadlocking the reader. A method receives one parameter value and returns one value. Register each method explicitly; incoming messages never evaluate Smalltalk code.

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
```

`export:` returns a `PRCReference`. The owner receives its **original object** if this reference comes back in a parameter or result. Exporting the same object twice on one connection returns the same reference identity. References may appear inside arrays and dictionaries; ordinary objects are not exported automatically. Existing `register:do:` handlers still receive just their one parameter value.

References are scoped to one live connection. Their wire representation is a reserved dictionary containing `$prc`, `session`, `owner`, `id`, and `meta`; ordinary application dictionaries cannot use `$prc` as a key. Each peer validates the session and owner before accepting a reference. The owner pins exported objects until the connection closes. **Do not export unbounded numbers of objects yet**; explicit release and leases come next.

## Protocol v2

- TCP bound to IPv4 loopback only. Remote access needs authentication and a secure transport in a later milestone.
- Persistent full-duplex connection. Both peers exchange `{"kind":"hello","version":2,"endpoint":"<UUID>"}` before reading requests; the handshake has a five-second per-read timeout. The two endpoint IDs form a unique session identity.
- Each frame has a four-byte **little-endian** unsigned payload length followed by MessagePack. Maximum frame size is 1 MiB, checked before allocation.
- Request: `{"t":0,"id":2,"m":"ping","p":null}`; response: `{"t":1,"id":2,"ok":true,"r":"pong"}` or `{"t":1,"id":2,"ok":false,"e":{"code":"HandlerError","message":"..."}}`; notification: `{"t":2,"m":"event","p":...}`.
- Values: nil, booleans, signed 64-bit and unsigned 64-bit integers, Float64, UTF-8 strings, ByteArrays, arrays, maps with string keys, and explicit `PRCReference` instances. Nesting is limited to 64. Symbols become strings. Arbitrary objects are rejected; call `export:` to create a reference.
- Multiple requests may be outstanding. Timeouts remove pending IDs; late responses are discarded. Disconnect fails all pending calls. Notifications have no response. Handlers run in separate Pharo processes. An unsupported or oversized handler result yields a `ResultEncoding` error response without dropping the session.

The MessagePack and frame classes remain value-only. Reference translation takes place at the session boundary. This release has no streaming or paging yet; large datasets will use a separate collection API above RPC. The 1 MiB limit is intentionally modest for control messages. Both peers must use protocol v2; v1 binaries do not connect to v2 binaries.

## Verification

Run the SUnit suite on a clean image:

```bash
./scripts/run-tests.sh /absolute/path/to/pharo /absolute/path/to/Pharo.image
```

The suite covers wire round trips, malformed values, concurrent requests, callbacks, notifications, errors, timeouts, disconnects, session ownership, and reference round trips. To exercise two **independent** headless images:

```bash
./scripts/two-image-smoke.sh /absolute/path/to/pharo /absolute/path/to/Pharo.image
```

The script copies the image into a temporary directory, loads the package in each copy, runs a server and client on separate VMs, and removes the copies afterward.

## Current limits

- The listener only accepts local connections and there is no authentication yet.
- A request starts a separate Pharo process. Add bounded execution/backpressure before exposing untrusted callers or very high concurrent request volume.
- MessagePack support is deliberately limited to the documented value types, and the wire version is fixed at 2.
- Exported objects are pinned until connection close; there is no explicit release or lease renewal yet.
- A `PRCReference` is an inert identity descriptor. Remote sends and transparent proxies are not implemented yet.
