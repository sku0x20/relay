const testing = @import("std").testing;
const sys = @import("../../main/darwin/sys.zig");

const UdpSocket = @import("../../main/darwin/UdpSocket.zig");
const SocketAddress = @import("../../main/SocketAddress.zig");

const localhost: SocketAddress = .{
    .addr = 0x7f000001,
    .port = 0,
};

test "event carries callback after register" {
    const kq = sys.kqueue();
    try testing.expect(kq != -1);
    defer _ = sys.close(kq);

    const sender = try UdpSocket.init(localhost);
    defer sender.deinit();
    var receiver = try UdpSocket.init(localhost);
    defer receiver.deinit();

    try receiver.register(kq);

    var payload = "hi".*;
    try sender.send(&.{ .data = &payload, .len = payload.len, .peer = receiver.address });

    var events: [1]sys.Kevent = undefined;
    const timeout: sys.Timespec = .{ .sec = 1, .nsec = 0 };
    try testing.expectEqual(1, sys.kevent(kq, null, 0, &events, events.len, &timeout));
    try testing.expectEqual(@as(?*anyopaque, &receiver.callback), events[0].udata);
}
