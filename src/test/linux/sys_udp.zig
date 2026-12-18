const std = @import("std");
const sys = @import("../../main/linux/sys.zig");

test "datagram received with sender address" {
    const receiver = sys.socket(sys.AF.INET, sys.SOCK.DGRAM, 0);
    try std.testing.expect(receiver >= 0);
    defer _ = sys.close(receiver);

    // port 0: the kernel picks a free one.
    var addr: sys.SockaddrIn = .{
        .port = 0,
        .addr = std.mem.nativeToBig(u32, sys.INADDR.LOOPBACK),
    };
    var len: u32 = @sizeOf(sys.SockaddrIn);
    try std.testing.expectEqual(0, sys.bind(receiver, &addr, len));
    try std.testing.expectEqual(0, sys.getsockname(receiver, &addr, &len));

    const sender = sys.socket(sys.AF.INET, sys.SOCK.DGRAM, 0);
    try std.testing.expect(sender >= 0);
    defer _ = sys.close(sender);
    try std.testing.expectEqual(2, sys.sendto(sender, "hi", 2, 0, &addr, len));

    // the first sendto bound the sender to a free port.
    var senderAddr: sys.SockaddrIn = undefined;
    try std.testing.expectEqual(0, sys.getsockname(sender, &senderAddr, &len));

    var buf: [16]u8 = undefined;
    var from: sys.SockaddrIn = undefined;
    var fromLen: u32 = @sizeOf(sys.SockaddrIn);
    try std.testing.expectEqual(2, sys.recvfrom(receiver, &buf, buf.len, 0, &from, &fromLen));
    try std.testing.expectEqualStrings("hi", buf[0..2]);
    try std.testing.expectEqual(senderAddr.port, from.port);
    try std.testing.expectEqual(std.mem.nativeToBig(u32, sys.INADDR.LOOPBACK), from.addr);
}

test "EAGAIN when nothing queued with NONBLOCK" {
    // Linux can set it right here. macOS needs fcntl.
    const socket = sys.socket(sys.AF.INET, sys.SOCK.DGRAM | sys.SOCK.NONBLOCK, 0);
    try std.testing.expect(socket >= 0);
    defer _ = sys.close(socket);

    var buf: [1]u8 = undefined;
    const rc = sys.recvfrom(socket, &buf, buf.len, 0, null, null);
    try std.testing.expectEqual(-1, rc);
    try std.testing.expectEqual(sys.E.AGAIN, sys.errno(rc));
}
