# Transfer policy

Every argument and result of an ordinary message (and of exported values
in general) follows one copy-versus-reference policy at the session
boundary:

| Value | Transfer |
| --- | --- |
| `nil`, booleans, supported floats, integers within MessagePack's signed/unsigned 64-bit range | Copy |
| `Symbol`s and Unicode `Character`s | Copy, preserving their Pharo type |
| `String`s and exact `ByteArray` instances up to 256 KiB | Copy |
| Collections, dictionaries, classes, compiled methods, blocks, larger values, other objects | One reference |
| A reference returning to its owning image | The original object, preserving local identity |

Notes on the policy:

- A copied mutable value is a **separate value** in the receiver: changes
  on one side do not appear on the other.
- Your application arrays and dictionaries are objects — they travel by
  reference. The invocation's own argument array is a structural
  envelope, not an application object.
- Compiled methods travel by **reference** even though Pharo implements
  them as `ByteArray` subclasses.
- Receiving a large collection does **not** eagerly export every element:
  you get one reference, and elements become references only when their
  page is read (see [Services — Paging collections](services.md)).
- A value too large for the frame limit fails encoding with an error;
  nothing is silently truncated.

## Blocks and callbacks

A block passed as an argument travels by reference and **executes in its
owning image**:

```smalltalk
seen := OrderedCollection new.
collection do: [ :each | seen add: each ].
```

Here the *target* iterates the collection and calls back into your image
for each element. Callback bodies run in an RPC handler process, so they
may send messages back to target objects — but they do not run in your UI
process, so any UI change inside a callback must be marshalled to the UI
process using your UI framework's deferred-execution mechanism.

The same applies in reverse: when the target returns a block, you receive
a proxy for it and `value:` executes there.

Explicitly registered handlers behave the same way: they run in handler
processes outside the reader, so a handler can call back into the image
that invoked it.

## Out of scope

These cross-image behaviors are not implemented and will signal errors or
misbehave if attempted:

- **Code migration**: remote code does not run in your image; only blocks
  execute where they were created.
- **Distributed non-local return**: a `^` inside a callback returns in its
  owning image, never across the wire.
- **Distributed exception unwinding**: an exception raised in a callback's
  image does not unwind the stack in the other image; it surfaces as a
  `PRCRemoteError` at the call boundary
  (see [Errors and concurrency](errors-and-concurrency.md)).

## Local versus target classes

A local class and a target class with the same name are **distinct
objects**. Before passing a class to target-side reflection, resolve the
target's class through `remote environment` (or `Classes.resolve`).
Likewise, a proxy cannot stand in for a local VM-layout object in a
primitive that needs a physical local array, method or class.
