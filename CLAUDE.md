# relay

## Git

- Commit after every meaningful change (a finished, working step), without waiting to be asked.

## Scratch

- Use `.tmp/` in the project (gitignored) for scratch files, not the system temp dir.

## Naming

- Crisp, short names.
- Struct fields are camelCase (`userData`), not Zig's snake_case.
- Test names are the outcome, then the condition if there is one: `readable after peer write`, `Again when nothing queued`. Six words at most, no articles, no `should`. Leave out the subject when the file already names it.

## Code

- Zig APIs from memory are usually from older versions and won't compile. Check the installed stdlib (`$(mise where zig)/lib/std`) before using one.

- `src/lib` does not import std: use `sys.zig` bindings and builtins (`@byteSwap`, `@bitCast`), and hand-write small helpers.
- Tests may use only these from std: `std.testing`, `std.mem.nativeToBig`, and `std.process` in e2e to run the relay binary. Ask before adding to this list.
- Never use std's socket or networking APIs, not even as the other end in a test: relay builds sockets from scratch. Use `UdpSocket`, or `sys.zig` in `sys_*` tests.
- No comments, doc comments included, unless they explain something non-obvious.
- Write comments in plain words and full sentences, for a reader who has not seen the discussion behind the code. Say what it is for, then why it is done this way: "All queues share this one, because it uses no data from the queue", not "Shared, stateless".
- No general-purpose Kqueue wrapper: one was tried and removed (70a35d8). Build on `sys.zig` directly.
- relay is a library first, with the CLI built on top. Library code never switches on the OS: platform differences go behind a vtable interface (`UdpSocket`, `EventQueue`).
- The one exception is `platform.zig`, only for types whose memory layout the kernel dictates (`Event`).
- The CLI (`src/cli`) uses the library like any other user, with `@import("relay")`. It may use std, except its socket and networking APIs.
- `src/lib.zig` is generated: run `zig build gen` after adding, renaming or removing a file in `src/lib`. A file whose main content is one struct is that struct (`Event.zig`), so that its name is not doubled.
- Startup code (the CLI) may switch on the OS to create that platform's implementations, e.g. `DarwinUdpSocket`.
- The library is transparent: its users can reach every part of it and replace any part with their own. Nothing is hidden as internal, not even `sys.zig`, because someone who writes their own `EventSource` needs it.
- Interfaces have no logic: each function only forwards to its own vtable entry, even when it could be built from another one (`deinit` from `close`). The behaviour lives in the implementations.
- Every interface is a vtable, even with a single function (`UdpCallback`), and has no other fields: never put one interface inside another. A struct implements it with a field, `source: EventSource = implement(DarwinUdpSocket, EventSource)`, and plain `pub` methods that take `self`. Never fill a vtable by hand.
- Implement an interface on the file's own struct when the thing itself is that interface and its methods need its data (`DarwinUdpSocket` is an `EventSource`). Use a small struct of its own when it is a different thing (`Waker`: a queue is not an event source), or when the same interface is needed twice, because a struct can hold only one field per interface type.
- An interface function that takes another interface (`EventQueue.register`) takes it as `anytype` and converts it with `upcast`, so callers pass `&socket` instead of `&socket.source`. This is the one thing it does besides forwarding. Its doc comment says which interface it needs, because the signature cannot. Vtables and implementations keep the real type, `*EventSource`.
- Don't write `@fieldParentPtr` outside `downcast.zig`. Use `implement` for calls that go through a vtable, and `downcast` where platform code needs its own type back from a common interface: macOS sockets need `kq` from an `*EventQueue`, and `kq` cannot be on the common interface. Nothing checks a downcast, so only use it where no other type is possible.

## Tests

- One behaviour per test, so it fails for one reason. Several asserts are fine when they describe the same outcome.
- Test what a caller can observe, not how it is done: `recv` returning `error.Again`, not the `O_NONBLOCK` flag.
- No two tests cover the same behaviour. Before adding one, check for an existing test to extend or replace.
- Stress tests and benchmarks are skipped unless run with `zig build test -Dstress`: start them with `if (!stress) return error.SkipZigTest;`, where `stress` comes from `build_options`.
- `src/test/darwin/sys_*.zig` call `sys.zig` directly and record kernel behaviour. Keep them raw: don't port, move or delete them. Abstractions get their own test files, shared by all platforms (`src/test/event`, `src/test/udp`). Shared tests get the implementations from `src/test/platform.zig` and never import a platform's folder.

## sys.zig

- Every constant gets a trailing comment with its C name: `pub const FILTER: i16 = -10; // EVFILT_USER`. Verify values in `$(xcrun --show-sdk-path)/usr/include` for macOS, and for Linux in `$(mise where zig)/lib/libc/include` (`generic-musl`, `any-linux-any`).
- Non-kevent constants are namespaced by C prefix in their own section, before `// --- kevent ---`: `// --- Sockets ---` with `AF.UNIX`, `SOCK.STREAM`.
- Kevent constants are grouped by filter, not by C prefix. Under `// --- Filters ---`, each filter is a namespace that holds its id and its NOTE flags: `USER.FILTER` (EVFILT_USER), `USER.TRIGGER` (NOTE_TRIGGER). Generic flags stay in `EV` (`EV.ADD`). A flag shared by several filters is repeated in each (`READ.LOWAT`, `WRITE.LOWAT`). C's flat EVFILT_/NOTE_ split hides which flags belong to which filter, and NOTE values collide across filters.
- All error code (`__error`, `E`, `errno`) goes under `// --- Errors ---` at the bottom of the file. New externs go above it.
