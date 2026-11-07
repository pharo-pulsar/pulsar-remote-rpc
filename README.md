# Pulsar Remote — object proxies and bounded RPC execution (v25)

Persistent, bidirectional communication between two Pharo 14 images.
Ordinary Smalltalk messages reach remote objects through canonical proxies.
Application objects and blocks travel by reference, supported small values
travel by copy, and collected references are released in batches. Catalog,
editing, testing, and live failure-inspection services are available on the
target image.

## Documentation

User-facing documentation lives in [`docs/`](docs/overview.md):

- [Overview](docs/overview.md) — what this is, a first example, limits at a glance
- [Getting started](docs/getting-started.md) — load, connect, first round trip
- [Using proxies](docs/using-proxies.md) — identity, local vs. forwarded selectors, reference management
- [Transfer policy](docs/transfer-policy.md) — what is copied, what is referenced, blocks and callbacks
- [Services](docs/services.md) — collections, class/method catalogs, guarded editing, notifications, tests, debug stops
- [Reference lifetime](docs/reference-lifetime.md) — retention, automatic cleanup, explicit release, limits
- [Errors and concurrency](docs/errors-and-concurrency.md) — error codes, lanes, timeouts, cancellation, diagnostics

## Load

From this repository, in both images:

```smalltalk
Metacello new
    baseline: 'PulsarRemoteRPC';
    repository: 'tonel:///absolute/path/to/pulsar-remote-rpc/src';
    load: 'tests'.
```

Packages are split by role: `PulsarRemoteRPC-Core` (transport and the generic
`Object`/`Collection`/`Classes` protocol, the only thing a minimal target image
needs), `PulsarRemoteRPC-Server` (test-running and code-edit services: needs
SUnit, AST and SHA256) and `PulsarRemoteRPC-Client` (remote inspection
presenters: needs NewTools and Spec). Groups `core`, `server`, `client` and
`full` (default) let each side load only what it uses — e.g. a headless target
loads `#('server')` while a Pulsar workstation loads `full`.

## Compatibility

Both peers must speak same version **currently 5**; other version peers 
are rejected at connect time. Update both images together. The listener 
remains on loopback; security hardening is outside this version's scope.
Version-by-version history is in [CHANGELOG.md](CHANGELOG.md).

## Project status

- **M6 — headless image services: complete.** Browse packages, classes,
  protocols and methods; read and change method source with revision
  checks; receive method-change events; run SUnit with results and
  progress. Class comments are read-only; class structure edits and
  general evaluation remain out of scope.
- **M6.1 — remote debugging: in progress.** Capturing a selected test
  failure before its context unwinds, paginated stack summaries with
  source locations, and frame inspection are implemented. Remaining
  slices: general unhandled-exception and explicit pause/breakpoint
  entry; explicit process control (step into, over, through, out,
  resume, restart frame, terminate) with stale-frame rejection and safe
  cleanup on disconnect/expiry; two-image verification of the full
  pause → step → resume flow.
- **Pulsar tool integration** (debugger, browsers) is a subsequent
  milestone; this library is currently plain Pharo-to-Pharo.

Current limits are summarized in [docs/overview.md](docs/overview.md) and
detailed across the docs pages.

## Verification

Run the SUnit suite on a clean image:

```bash
./scripts/run-tests.sh /absolute/path/to/pharo /absolute/path/to/Pharo.image
```

The 79-test suite covers wire round trips, concurrency and scheduling,
cancellation, callback reentrancy, session ownership and caps, proxies,
paging, catalogs, guarded editing, notifications, and the test and debug
services.

To exercise two **independent** headless images (object sends, callback
reentrancy, cleanup, the full browse/edit/test/debug workflow, and abrupt
VM-exit recovery):

```bash
./scripts/two-image-smoke.sh /absolute/path/to/pharo /absolute/path/to/Pharo.image
```

Reproducible latency/concurrency benchmark:

```bash
./scripts/benchmark.sh /absolute/path/to/pharo /absolute/path/to/Pharo.image
```

On the Pharo 14 build used for verification, 500 sequential 1 KiB echoes
took 57–76 ms (~6.5–8.8k calls/s) and 640 concurrent echoes ~890 ms
(~720 calls/s), with interactive echoes staying responsive during a 500 ms
bulk operation. Local measurements, not portable targets.
