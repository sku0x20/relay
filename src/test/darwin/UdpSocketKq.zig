const testing = @import("std").testing;

const DarwinEventQueue = @import("../../main/darwin/EventQueue.zig");
const DarwinUdpSocket = @import("../../main/darwin/UdpSocket.zig");
const Event = @import("../../main/event/Event.zig").Event;
const EventLoop = @import("../../main/event/EventLoop.zig");
const Datagram = @import("../../main/udp/Datagram.zig");
const UdpSocket = @import("../../main/udp/UdpSocket.zig");
const UdpCallback = @import("../../main/udp/UdpCallback.zig");
const SocketAddress = @import("../../main/SocketAddress.zig");

const localhost: SocketAddress = .{
    .addr = 0x7f000001,
    .port = 0,
};

const Receiver = struct {
    callback: UdpCallback = .{ .onReadable = onReadable },
    buf: [16]u8 = undefined,
    len: usize = 0,

    fn onReadable(callback: *UdpCallback, socket: *UdpSocket) void {
        const self: *Receiver = @fieldParentPtr("callback", callback);

        var datagram: Datagram = .{ .data = &self.buf, .len = 0, .peer = undefined };
        socket.recv(&datagram) catch return;
        self.len = datagram.len;
    }
};

test "datagram received in onReadable" {
    var queue = try DarwinEventQueue.init();
    defer queue.close() catch {};
    var loop: EventLoop = .{ .queue = &queue.eventQueue };

    var sender = try DarwinUdpSocket.init(localhost);
    defer sender.deinit();
    var socket = try DarwinUdpSocket.init(localhost);
    defer socket.deinit();

    var receiver: Receiver = .{};
    socket.udpSocket.setReadCallback(&receiver.callback);
    try queue.eventQueue.register(&socket.source);

    var payload = "hi".*;
    try sender.send(&.{ .data = &payload, .len = payload.len, .peer = socket.address });

    try loop.runOnce(1000);

    try testing.expectEqualStrings("hi", receiver.buf[0..receiver.len]);
}

test "no events after unregister" {
    var queue = try DarwinEventQueue.init();
    defer queue.close() catch {};
    var loop: EventLoop = .{ .queue = &queue.eventQueue };

    var sender = try DarwinUdpSocket.init(localhost);
    defer sender.deinit();
    var socket = try DarwinUdpSocket.init(localhost);
    defer socket.deinit();

    try queue.eventQueue.register(&socket.source);
    queue.eventQueue.unregister(&socket.source);

    var payload = "hi".*;
    try sender.send(&.{ .data = &payload, .len = payload.len, .peer = socket.address });

    var events: [1]Event = undefined;
    try testing.expectEqual(0, try queue.wait(&events, 100, &loop.removeCallback));
}

// Each one closes the other, because kqueue does not promise which is called first.
const Closer = struct {
    callback: UdpCallback = .{ .onReadable = closeOther },
    other: *UdpSocket,
    calls: usize = 0,

    fn closeOther(callback: *UdpCallback, _: *UdpSocket) void {
        const self: *Closer = @fieldParentPtr("callback", callback);
        self.calls += 1;
        self.other.close() catch unreachable;
    }
};

test "no onReadable after close" {
    var queue = try DarwinEventQueue.init();
    defer queue.close() catch {};
    var loop: EventLoop = .{ .queue = &queue.eventQueue };

    var sender = try DarwinUdpSocket.init(localhost);
    defer sender.deinit();
    var first = try DarwinUdpSocket.init(localhost);
    defer first.deinit();
    var second = try DarwinUdpSocket.init(localhost);
    defer second.deinit();

    var firstCloser: Closer = .{ .other = &second.udpSocket };
    var secondCloser: Closer = .{ .other = &first.udpSocket };
    first.udpSocket.setReadCallback(&firstCloser.callback);
    second.udpSocket.setReadCallback(&secondCloser.callback);
    try queue.eventQueue.register(&first.source);
    try queue.eventQueue.register(&second.source);

    var payload = "hi".*;
    try sender.send(&.{ .data = &payload, .len = payload.len, .peer = first.address });
    try sender.send(&.{ .data = &payload, .len = payload.len, .peer = second.address });
    try waitReady(&queue, &loop, 2);

    try loop.runOnce(1000);

    try testing.expectEqual(1, firstCloser.calls + secondCloser.calls);
}

// Both sockets must be readable before the loop runs, so that their events are in the same batch.
fn waitReady(queue: *DarwinEventQueue, loop: *EventLoop, count: usize) !void {
    var events: [4]Event = undefined;
    for (0..100) |_| {
        if (try queue.wait(&events, 0, &loop.removeCallback) == count) return;
        try testing.io.sleep(.fromMilliseconds(1), .awake);
    }
    return error.Timeout;
}
