# relay library

How to use the library. This describes what works today; what is planned is in `TODO.md`. Only macOS is supported so far.

## Pieces

- **`UdpSocket`**: a nonblocking UDP socket. You create the platform's version (`DarwinUdpSocket.init`) and use it through this interface.
- **`UdpCallback`**: your code, called when a socket has something to read.
- **`EventQueue`**: waits for the kernel to report events. You create the platform's version (`DarwinEventQueue.init`).
- **`EventLoop`**: waits on the queue and calls the callbacks, until `stop` is called.

## Example

An echo server that sends every datagram back to its sender:

```zig
const Echo = struct {
    callback: UdpCallback = .{ .onReadable = onReadable },
    buf: [1500]u8 = undefined,

    fn onReadable(callback: *UdpCallback, socket: *UdpSocket) void {
        const self: *Echo = @fieldParentPtr("callback", callback);
        var datagram: Datagram = .{ .data = &self.buf, .len = 0, .peer = undefined };
        socket.recv(&datagram) catch return;
        socket.send(&datagram) catch return;
    }
};
```

```zig
var queue = try DarwinEventQueue.init();
defer queue.close() catch {};
var loop: EventLoop = .{ .queue = &queue.eventQueue };

var socket = try DarwinUdpSocket.init(.{ .addr = 0x7f000001, .port = 9000 });
defer socket.deinit();

var echo: Echo = .{};
try socket.udpSocket.register(&queue.eventQueue, &echo.callback);

try loop.run();
```

Reading one datagram per call is enough: if more are waiting, `onReadable` is called again.

## Threads

- A loop and its sockets belong to the thread that runs the loop. Only `stop` may be called from another thread.
- Sockets that depend on each other, such as both ends of a pipe, must share a loop, because closing one closes the other.
- To use more threads, run one loop per thread and give each loop whole pipes.
- Callbacks must not do slow work, because every socket on the loop waits for them. Copy the data and hand it to another thread. A short lock for that, such as pushing to a shared queue, is fine.

## Closing

- Close a socket before you free its memory. The queue keeps a pointer to it until then.
- The socket and its `UdpCallback` must not move between `register` and `close`.
- If a callback closes a different socket, do not free that socket until `runOnce` has returned. The loop may still have an event for it.

## Errors

- `error.Again` from `recv` means nothing is waiting to be read.
- `error.Again` from `send` means the kernel had no room and the datagram was not sent. It is not queued or retried.
- A signal does not stop the loop, but `runOnce` may return before its timeout because of one.
