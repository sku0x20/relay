const testing = @import("std").testing;
const sys = @import("../../main/darwin/sys.zig");
const utils = @import("../../main/darwin/utils.zig");

const EventCallback = @import("../../main/event/Event.zig").EventCallback;
const DarwinUdpSocket = @import("../../main/darwin/UdpSocket.zig");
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
    const kq = sys.kqueue();
    try testing.expect(kq != -1);
    defer _ = sys.close(kq);

    const sender = try DarwinUdpSocket.init(localhost);
    defer sender.deinit();
    var socket = try DarwinUdpSocket.init(localhost);
    defer socket.deinit();

    var receiver: Receiver = .{};
    try socket.register(kq, &receiver.callback);

    var payload = "hi".*;
    try sender.send(&.{ .data = &payload, .len = payload.len, .peer = socket.address });

    var events: [1]sys.Kevent = undefined;
    const timeout: sys.Timespec = .{ .sec = 1, .nsec = 0 };
    try testing.expectEqual(1, sys.kevent(kq, null, 0, &events, events.len, &timeout));

    const callback: *EventCallback = @ptrCast(@alignCast(events[0].udata.?));
    callback.onEvent(callback, utils.toEvent(&events[0]));

    try testing.expectEqualStrings("hi", receiver.buf[0..receiver.len]);
}
