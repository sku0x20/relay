const testing = @import("std").testing;

const DarwinEventQueue = @import("../../main/darwin/EventQueue.zig");
const DarwinUdpSocket = @import("../../main/darwin/UdpSocket.zig");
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

    const sender = try DarwinUdpSocket.init(localhost);
    defer sender.deinit();
    var socket = try DarwinUdpSocket.init(localhost);
    defer socket.deinit();

    var receiver: Receiver = .{};
    try socket.udpSocket.register(&queue.eventQueue, &receiver.callback);

    var payload = "hi".*;
    try sender.send(&.{ .data = &payload, .len = payload.len, .peer = socket.address });

    try loop.runOnce(1000);

    try testing.expectEqualStrings("hi", receiver.buf[0..receiver.len]);
}
