# Pulsar Remote RPC (first milestone)

Persistent, bidirectional RPC between two Pharo 14 images. This is an independent communication layer; remote object references, proxies, leases and collection paging will be separate packages.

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

## Protocol v1

- TCP bound to IPv4 loopback only. Remote access needs authentication and a secure transport in a later milestone.
- Persistent full-duplex connection. Both peers send `{"kind":"hello","version":1}` before reading the other's handshake; the handshake has a five-second per-read timeout.
- Each frame has a four-byte **little-endian** unsigned payload length followed by MessagePack. Maximum frame size is 1 MiB, checked before allocation.
- Request: `{"t":0,"id":2,"m":"ping","p":null}`; response: `{"t":1,"id":2,"ok":true,"r":"pong"}` or `{"t":1,"id":2,"ok":false,"e":{"code":"HandlerError","message":"..."}}`; notification: `{"t":2,"m":"event","p":...}`.
- Values: nil, booleans, signed 64-bit and unsigned 64-bit integers, Float64, UTF-8 strings, ByteArrays, arrays, and maps with string keys. Nesting is limited to 64. Symbols become strings. Arbitrary objects are rejected; they will use a separate reference representation later.
- Multiple requests may be outstanding. Timeouts remove pending IDs; late responses are discarded. Disconnect fails all pending calls. Notifications have no response. Handlers run in separate Pharo processes. An unsupported or oversized handler result yields a `ResultEncoding` error response without dropping the session.

The session layer uses a codec and frame class with no knowledge of object proxies. This first milestone has no streaming or paging yet; large datasets will use a separate collection API above RPC. The 1 MiB limit is intentionally modest for control messages.

## Verification

Run the SUnit classes `PRCCodecTest` and `PRCConnectionTest` for wire round trips, malformed values, concurrent requests, callbacks, notifications, errors, timeouts and disconnects. To exercise two **independent** headless images:

```bash
./scripts/two-image-smoke.sh /absolute/path/to/pharo /absolute/path/to/Pharo.image
```

The script copies the image into a temporary directory, loads the package in each copy, runs a server and client on separate VMs, and removes the copies afterward.

## Current limits

- The listener only accepts local connections and there is no authentication yet.
- A request starts a separate Pharo process. Add bounded execution/backpressure before exposing untrusted callers or very high concurrent request volume.
- MessagePack support is deliberately limited to the documented value types, and the wire version is fixed at 1.
