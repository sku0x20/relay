const testing = @import("std").testing;
const sys = @import("../../main/darwin/sys.zig");
const utils = @import("../../main/darwin/utils.zig");

const Callback = @import("../../main/Callback.zig");
const Event = @import("../../main/Event.zig").Event;
const UdpSocket = @import("../../main/darwin/UdpSocket.zig");
const SocketAddress = @import("../../main/SocketAddress.zig");

const localhost: SocketAddress = .{
    .addr = 0x7f000001,
    .port = 0,
};

const Receiver = struct {
    callback: Callback = .{ .onEvent = onEvent },
    socket: UdpSocket,
    buf: [16]u8 = undefined,
    len: usize = 0,

    fn onEvent(callback: *Callback, event: *const Event) void {
        const self: *Receiver = @fieldParentPtr("callback", callback);
        if (utils.toKevent(event).filter != sys.READ.FILTER) return;

        var datagram: UdpSocket.Datagram = .{ .data = &self.buf, .len = 0, .peer = undefined };
        self.socket.recv(&datagram) catch return;
        self.len = datagram.len;
    }
};

test "datagram received through callback" {
    const kq = sys.kqueue();
    try testing.expect(kq != -1);
    defer _ = sys.close(kq);

    const sender = try UdpSocket.init(localhost);
    defer sender.deinit();
    var receiver: Receiver = .{ .socket = try UdpSocket.init(localhost) };
    defer receiver.socket.deinit();

    const changes = [_]sys.Kevent{.{
        .ident = @intCast(receiver.socket.socket),
        .filter = sys.READ.FILTER,
        .flags = sys.EV.ADD,
        .fflags = 0,
        .data = 0,
        .udata = &receiver.callback,
    }};
    try testing.expectEqual(0, sys.kevent(kq, &changes, changes.len, null, 0, null));

    var payload = "hi".*;
    try sender.send(&.{ .data = &payload, .len = payload.len, .peer = receiver.socket.address });

    var events: [1]sys.Kevent = undefined;
    const timeout: sys.Timespec = .{ .sec = 1, .nsec = 0 };
    try testing.expectEqual(1, sys.kevent(kq, null, 0, &events, events.len, &timeout));

    const callback: *Callback = @ptrCast(@alignCast(events[0].udata.?));
    callback.onEvent(callback, utils.toEvent(&events[0]));

    try testing.expectEqualStrings("hi", receiver.buf[0..receiver.len]);
}
