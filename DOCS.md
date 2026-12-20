# Using the library

Add relay as a dependency, and its module to your program in `build.zig`:

```zig
const relay = b.dependency("relay", .{ .target = target, .optimize = optimize });
exe.root_module.addImport("relay", relay.module("relay"));
```

Names follow the folders in `src/lib`, and nothing is hidden:

```zig
const relay = @import("relay");

var queue = try relay.darwin.EventQueue.init(); // relay.linux.EventQueue on Linux
var loop = relay.event.EventLoop.init(&queue);
```

# Event sources

Anything the queue can listen to is an `EventSource`. Register it with `queue.register(&thing)`, and the loop calls its `onEvent` each time the kernel reports it.

**Every event must have a source.** The loop calls `event.source().onEvent(event)` without checking, so the source has to give the kernel a pointer to itself in `add`. On macOS that is `udata`, on Linux it is `data` in `epoll_event`. For example, on macOS:

```zig
const Pipe = struct {
    fd: i32,
    source: EventSource = implement(Pipe, EventSource),

    pub fn add(self: *Pipe, queue: *EventQueue) EventQueue.Error!void {
        try self.change(queue, sys.EV.ADD);
    }

    pub fn remove(self: *Pipe, queue: *EventQueue) void {
        self.change(queue, sys.EV.DELETE) catch {};
    }

    pub fn onEvent(self: *Pipe, event: *const Event) void {
        // Read from self.fd.
    }

    fn change(self: *Pipe, queue: *EventQueue, flags: u16) EventQueue.Error!void {
        const changes = [_]sys.Kevent{.{
            .ident = @intCast(self.fd),
            .filter = sys.READ.FILTER,
            .flags = flags,
            .fflags = 0,
            .data = 0,
            .udata = &self.source, // Required: this is how the loop finds the source.
        }};
        const kq = downcast(DarwinEventQueue, queue).kq;
        if (sys.kevent(kq, &changes, changes.len, null, 0, null) == -1) return error.Unexpected;
    }
};

try queue.register(&pipe);
```

`udata` must be `&self.source`, not `self`. Interface functions accept both, but `udata` takes any pointer without converting it, so `self` compiles and then breaks when the first event arrives.

If `udata` is missing, the loop panics on the first event in Debug and ReleaseSafe builds. ReleaseFast and ReleaseSmall do not check, so anything can happen there.

If there is nothing to do for an event, still give it a source, with an `onEvent` that does nothing. The queue does this itself: `wake` only has to end the wait, so its event has a source that does nothing.

The kernel keeps the pointer, so a source may not move or be freed until it is unregistered.

# Running out of FDs

`accept` returns `error.NoFds` when the process, or the whole system, has too many files open. **The client that was waiting is dropped:** it connects, and is disconnected right away. This is the same on every platform. There is nothing to clean up, and the listener accepts clients again as soon as an FD is free.

Dropping the client keeps the loop from spinning. A client that keeps waiting makes the kernel report the listener again at once, so the loop would use a full CPU core until an FD is free.

How it works:

- **macOS:** the kernel drops the client itself when `accept` fails.
- **Linux:** the kernel keeps the client waiting, and the only way to drop it is to accept it, which needs an FD. So `LinuxTcpListener` keeps a spare one. It closes the spare, accepts the client, closes it, and opens the spare again. This costs one extra FD for each listener.

On Linux, another thread or process can take the FD before the spare is open again. Until the listener gets a new spare, clients are not dropped but keep waiting, and the loop spins until an FD is free.

If you write your own `TcpListener`, drop the client as well before you return `error.NoFds`.

# Closing a socket

`close` can be called from any thread. Once it returns, the loop no longer uses the socket, so it can be freed.

From another thread, `close` waits until the loop has finished its current callbacks. So do not call it while holding a lock that a callback also takes: the callback waits for the lock, `close` waits for the callback, and both are stuck forever.

Take the socket out of the shared data under the lock, unlock, then close it:

```zig
// Wrong: a callback waiting for the mutex can never finish, so close never returns.
mutex.lock();
const user = users.remove(id);
user.socket.close() catch {};
mutex.unlock();

// Right: the mutex is free again before close waits.
mutex.lock();
const user = users.remove(id);
mutex.unlock();
user.socket.close() catch {};
```

Locks inside callbacks are fine otherwise, for example to push a datagram to a queue that a worker thread reads.

Not built yet: closing from another thread. Until it is, call `close` only on the loop's thread.
