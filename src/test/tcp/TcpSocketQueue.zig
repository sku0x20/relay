const testing = @import("std").testing;
const platform = @import("../platform.zig").platform;
const sys = platform.sys;
const utils = @import("utils.zig");

const Event = @import("../../lib/event/Event.zig");
const EventLoop = @import("../../lib/event/EventLoop.zig");
const TcpCallback = @import("../../lib/tcp/TcpCallback.zig");
const TcpSocket = @import("../../lib/tcp/TcpSocket.zig");
const implement = @import("../../lib/polymorphism/implement.zig").implement;

const Reader = struct {
    callback: TcpCallback = implement(Reader, TcpCallback),
    buf: [16]u8 = undefined,
    // Null until a read succeeds, because 0 means the peer closed.
    len: ?usize = null,
    writable: usize = 0,

    pub fn onReadable(self: *Reader, socket: *TcpSocket) void {
        self.len = socket.read(&self.buf) catch return;
    }

    pub fn onWritable(self: *Reader, _: *TcpSocket) void {
        self.writable += 1;
    }
};

test "bytes read in onReadable" {
    var queue = try platform.EventQueue.init();
    defer queue.close() catch {};
    var loop = EventLoop.init(&queue);

    var pair = try utils.Pair.init();
    defer _ = sys.close(pair.client);
    defer pair.socket.deinit();

    var reader: Reader = .{};
    pair.socket.tcpSocket.setCallback(&reader);
    try queue.eventQueue.register(&pair.socket);

    try testing.expectEqual(2, sys.send(pair.client, "hi", 2, 0));
    try loop.runOnce(1000);

    try testing.expectEqualStrings("hi", reader.buf[0..reader.len.?]);
}

test "onReadable after peer close" {
    var queue = try platform.EventQueue.init();
    defer queue.close() catch {};
    var loop = EventLoop.init(&queue);

    var pair = try utils.Pair.init();
    defer pair.socket.deinit();

    var reader: Reader = .{};
    pair.socket.tcpSocket.setCallback(&reader);
    try queue.eventQueue.register(&pair.socket);

    _ = sys.close(pair.client);
    try loop.runOnce(1000);

    try testing.expectEqual(0, reader.len);
}

test "no events after unregister" {
    var queue = try platform.EventQueue.init();
    defer queue.close() catch {};
    var loop = EventLoop.init(&queue);

    var pair = try utils.Pair.init();
    defer _ = sys.close(pair.client);
    defer pair.socket.deinit();

    try queue.eventQueue.register(&pair.socket);
    queue.eventQueue.unregister(&pair.socket);

    try testing.expectEqual(2, sys.send(pair.client, "hi", 2, 0));

    var events: [1]Event = undefined;
    try testing.expectEqual(0, try queue.eventQueue.wait(&events, 100, &loop));
}

test "close unregisters" {
    var queue = try platform.EventQueue.init();
    defer queue.close() catch {};
    var recorder: utils.Recorder = .{};

    var pair = try utils.Pair.init();
    defer _ = sys.close(pair.client);
    try queue.eventQueue.register(&pair.socket);
    var events: [1]Event = undefined;
    _ = try queue.eventQueue.wait(&events, 0, &recorder);

    try pair.socket.tcpSocket.close();

    try testing.expectEqual(&pair.socket.source, recorder.removed);
}

test "onWritable once when room again" {
    var queue = try platform.EventQueue.init();
    defer queue.close() catch {};
    var loop = EventLoop.init(&queue);

    var pair = try utils.Pair.init();
    defer _ = sys.close(pair.client);
    defer pair.socket.deinit();

    var reader: Reader = .{};
    pair.socket.tcpSocket.setCallback(&reader);
    try queue.eventQueue.register(&pair.socket);

    const written = try pair.socket.tcpSocket.write(&big);
    try testing.expect(written < big.len);
    try drain(pair.client, written);
    try loop.runOnce(1000);
    try loop.runOnce(100);

    try testing.expectEqual(1, reader.writable);
}

test "onWritable after Again" {
    var queue = try platform.EventQueue.init();
    defer queue.close() catch {};
    var loop = EventLoop.init(&queue);

    var pair = try utils.Pair.init();
    defer _ = sys.close(pair.client);
    defer pair.socket.deinit();

    var reader: Reader = .{};
    pair.socket.tcpSocket.setCallback(&reader);

    // Not registered yet, so none of these writes asks for `onWritable`.
    var total = try fill(&pair.socket.tcpSocket);
    try queue.eventQueue.register(&pair.socket);
    // One byte is written or not, but never in part.
    while (pair.socket.tcpSocket.write("a")) |n| total += n else |err| try testing.expectEqual(error.Again, err);
    try drain(pair.client, total);
    try loop.runOnce(1000);

    try testing.expectEqual(1, reader.writable);
}

test "no onWritable after unregister" {
    var queue = try platform.EventQueue.init();
    defer queue.close() catch {};
    var loop = EventLoop.init(&queue);

    var pair = try utils.Pair.init();
    defer _ = sys.close(pair.client);
    defer pair.socket.deinit();
    try queue.eventQueue.register(&pair.socket);

    const total = try fill(&pair.socket.tcpSocket);
    queue.eventQueue.unregister(&pair.socket);
    try drain(pair.client, total);

    var events: [1]Event = undefined;
    try testing.expectEqual(0, try queue.eventQueue.wait(&events, 100, &loop));
}

test "no events after complete write" {
    var queue = try platform.EventQueue.init();
    defer queue.close() catch {};
    var loop = EventLoop.init(&queue);

    var pair = try utils.Pair.init();
    defer _ = sys.close(pair.client);
    defer pair.socket.deinit();
    try queue.eventQueue.register(&pair.socket);

    try testing.expectEqual(2, try pair.socket.tcpSocket.write("hi"));

    var events: [1]Event = undefined;
    try testing.expectEqual(0, try queue.eventQueue.wait(&events, 100, &loop));
}

test "both callbacks when readable and writable" {
    var queue = try platform.EventQueue.init();
    defer queue.close() catch {};
    var loop = EventLoop.init(&queue);

    var pair = try utils.Pair.init();
    defer _ = sys.close(pair.client);
    defer pair.socket.deinit();

    var reader: Reader = .{};
    pair.socket.tcpSocket.setCallback(&reader);
    try queue.eventQueue.register(&pair.socket);

    try drain(pair.client, try fill(&pair.socket.tcpSocket));
    try testing.expectEqual(2, sys.send(pair.client, "hi", 2, 0));
    // Linux reports them one after the other, macOS can report both at once.
    for (0..2) |_| try loop.runOnce(100);

    try testing.expectEqual(2, reader.len);
    try testing.expectEqual(1, reader.writable);
}

const Closer = struct {
    callback: TcpCallback = implement(Closer, TcpCallback),
    calls: usize = 0,

    pub fn onReadable(self: *Closer, socket: *TcpSocket) void {
        self.calls += 1;
        socket.close() catch unreachable;
    }

    pub fn onWritable(self: *Closer, socket: *TcpSocket) void {
        self.onReadable(socket);
    }
};

test "no second callback after close" {
    var queue = try platform.EventQueue.init();
    defer queue.close() catch {};
    var loop = EventLoop.init(&queue);

    var pair = try utils.Pair.init();
    defer _ = sys.close(pair.client);

    var closer: Closer = .{};
    pair.socket.tcpSocket.setCallback(&closer);
    try queue.eventQueue.register(&pair.socket);

    try drain(pair.client, try fill(&pair.socket.tcpSocket));
    try testing.expectEqual(2, sys.send(pair.client, "hi", 2, 0));
    // Long enough for the socket to be both readable and writable, so that both are in the same batch.
    try testing.io.sleep(.fromMilliseconds(20), .awake);
    try loop.runOnce(1000);

    try testing.expectEqual(1, closer.calls);
}

// More than the kernel has room for.
var big: [16 << 20]u8 = @splat('a');

// Writes until there is no room left, and returns how many bytes that took.
fn fill(socket: *TcpSocket) !usize {
    const data: [4096]u8 = @splat('a');
    var total: usize = 0;
    while (true) total += socket.write(&data) catch |err| return if (err == error.Again) total else err;
}

// Reads `total` bytes on the client's side.
fn drain(client: i32, total: usize) !void {
    var buf: [4096]u8 = undefined;
    var left = total;
    while (left > 0) {
        const n = sys.recv(client, &buf, @min(buf.len, left), 0);
        try testing.expect(n > 0);
        left -= @intCast(n);
    }
}
