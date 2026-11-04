# v24 — object proxies and automatic reference cleanup

Completed 4 November 2026, from v23 (wire version 3).

Ordinary Smalltalk sends now reach target objects through canonical weakly cached proxies. The target globals are available as `remote environment`. Arguments and results share one object policy; arrays and dictionaries are application objects by default. Symbols and Characters retain their types, compiled methods remain references, and block callbacks can reenter the target.

Default object retention lasts for the session and survives long image pauses. A background process releases collected references in batches of at most 1,000 IDs. Publication generations protect newer references from delayed releases. Reader-side reference resolution protects running calls, unused late responses are reclaimed, and automatic exports are rolled back on message-encoding failure. Invalid owner references do not strand later exports in a rejected message. Disconnect, server stop, and client VM exit clear session exports.

Documentation update: every class now has a responsibility comment; user-facing classes include examples from the target and client images. Method comments explain the local registration and remote invocation contract, plus transport, reference lifetime, paging, editing, testing, and debug behavior. No protocol or behavior changed in this update.

## Compatibility

Update both images together: the wire version is now **4**. Existing catalog, editing, notification, testing, and captured-failure inspection services remain available. Manage proxies through their connection (`referenceFor:`, `invoke:selector:arguments:timeoutMilliseconds:`, `release:timeoutMilliseconds:`); messages named `metadata`, `reference`, `connection`, and `release` now address the target. A paging view retains the canonical proxy through `remoteObject`.

## Validation

Tested on Pharo 14.0.0 SNAPSHOT, build 789, commit `e649a7f87c97e545aed95d4024132dd1f447bf97`, Linux 64-bit.

- **73 SUnit tests passed**, including the original 46 regression tests adapted where the API intentionally changed.
- **Independent-VM smoke workflow passed**: object sends, canonical identity, callback reentrancy, target block execution, typed values, compiled-method/source navigation, application-object owner return, collection paging, automatic GC cleanup, and client VM exit without calling connection close.
- **Existing two-image IDE workflow passed**: browsing, guarded editing, method creation/removal, notifications, SUnit results and progress, captured failures, live frame inspection, and stop release/timeout/disconnect cleanup.
- The shell runners passed syntax validation. Both runners include the image's `.sources` file when staging a clean copy.

Run `scripts/run-tests.sh` and `scripts/two-image-smoke.sh` with a Pharo launcher and clean Pharo 14 image, as described in README.md.

## Defined scope

This is automatic reference reclamation with explicit resource ownership, rather than a tracing distributed cycle collector. Retained callbacks must be cancelled when their owner closes; arbitrary cycles across the two images are not automatically collected. Code migration, distributed non-local returns, complete remote `DebugSession` execution control, and Pulsar presenter migration remain subsequent work. Local operation is the target; security hardening was not added.
