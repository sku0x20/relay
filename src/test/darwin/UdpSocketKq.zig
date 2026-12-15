const testing = @import("std").testing;
const sys = @import("../../main/darwin/sys.zig");

const UdpSocket = @import("../../main/darwin/UdpSocket.zig");
const SocketAddress = @import("../../main/SocketAddress.zig");

const localhost: SocketAddress = .{
    .addr = 0x7f000001,
    .port = 0,
};

test "readable after datagram arrives" {
    const kq = sys.kqueue();
    try testing.expect(kq != -1);
    defer _ = sys.close(kq);

    const sender = try UdpSocket.init(localhost);
    defer sender.deinit();
    const receiver = try UdpSocket.init(localhost);
    defer receiver.deinit();

    const changes = [_]sys.Kevent{.{
        .ident = @intCast(receiver.socket),
        .filter = sys.READ.FILTER,
        .flags = sys.EV.ADD,
        .fflags = 0,
        .data = 0,
        .udata = null,
    }};
    try testing.expectEqual(0, sys.kevent(kq, &changes, changes.len, null, 0, null));

    var payload = "hi".*;
    try sender.send(&.{ .data = &payload, .len = payload.len, .peer = receiver.address });

    var events: [1]sys.Kevent = undefined;
    const timeout: sys.Timespec = .{ .sec = 1, .nsec = 0 };
    try testing.expectEqual(1, sys.kevent(kq, null, 0, &events, events.len, &timeout));
    try testing.expectEqual(changes[0].ident, events[0].ident);
}
