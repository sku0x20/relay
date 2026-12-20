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

    pub fn onReadable(self: *Reader, socket: *TcpSocket) void {
        self.len = socket.read(&self.buf) catch return;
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
