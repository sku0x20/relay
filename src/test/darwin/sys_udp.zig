const std = @import("std");
const sys = @import("../../main/darwin/sys.zig");
const stress = @import("build_options").stress;

test "datagrams read one per recv" {
    const receiver = sys.socket(sys.AF.INET, sys.SOCK.DGRAM, 0);
    try std.testing.expect(receiver >= 0);
    defer _ = sys.close(receiver);

    // port 0: the kernel picks a free one. No listen or accept.
    var addr: sys.SockaddrIn = .{
        .port = 0,
        .addr = std.mem.nativeToBig(u32, sys.INADDR.LOOPBACK),
    };
    var len: u32 = @sizeOf(sys.SockaddrIn);
    try std.testing.expectEqual(0, sys.bind(receiver, &addr, len));
    // read back which port it picked.
    try std.testing.expectEqual(0, sys.getsockname(receiver, &addr, &len));

    const kq = sys.kqueue();
    defer _ = sys.close(kq);

    // CLEAR: report again only when another datagram lands.
    const add = [_]sys.Kevent{.{
        .ident = @intCast(receiver),
        .filter = sys.READ.FILTER,
        .flags = sys.EV.ADD | sys.EV.CLEAR,
        .fflags = 0,
        .data = 0,
        .udata = null,
    }};
    try std.testing.expectEqual(0, sys.kevent(kq, &add, add.len, null, 0, null));

    const sender = sys.socket(sys.AF.INET, sys.SOCK.DGRAM, 0);
    try std.testing.expect(sender >= 0);
    defer _ = sys.close(sender);

    // loopback delivers asynchronously, after sendto returns, so wait.
    const second: sys.Timespec = .{ .sec = 1, .nsec = 0 };
    var events: [1]sys.Kevent = undefined;

    // no connection: each datagram carries its destination.
    try std.testing.expectEqual(2, sys.sendto(sender, "hi", 2, 0, &addr, len));
    try std.testing.expectEqual(1, sys.kevent(kq, null, 0, &events, events.len, &second));
    try std.testing.expectEqual(2, events[0].data);

    // fires only once "there" lands, so both are queued.
    try std.testing.expectEqual(5, sys.sendto(sender, "there", 5, 0, &addr, len));
    try std.testing.expectEqual(1, sys.kevent(kq, null, 0, &events, events.len, &second));
    // data counts bytes across all queued datagrams, not the next one's size.
    try std.testing.expectEqual(7, events[0].data);

    // the first sendto bound the sender to an ephemeral port.
    var sender_addr: sys.SockaddrIn = undefined;
    var sender_len: u32 = @sizeOf(sys.SockaddrIn);
    try std.testing.expectEqual(0, sys.getsockname(sender, &sender_addr, &sender_len));
    try std.testing.expect(sender_addr.port != 0);

    // room for both, but each recvfrom returns a single datagram, along
    // with who sent it: the only way to reply on an unconnected socket.
    var buf: [16]u8 = undefined;
    var from: sys.SockaddrIn = undefined;
    var from_len: u32 = @sizeOf(sys.SockaddrIn);
    try std.testing.expectEqual(2, sys.recvfrom(receiver, &buf, buf.len, 0, &from, &from_len));
    try std.testing.expectEqualStrings("hi", buf[0..2]);
    try std.testing.expectEqual(sender_addr.port, from.port);
    try std.testing.expectEqual(std.mem.nativeToBig(u32, sys.INADDR.LOOPBACK), from.addr);

    try std.testing.expectEqual(5, sys.recvfrom(receiver, &buf, buf.len, 0, &from, &from_len));
    try std.testing.expectEqualStrings("there", buf[0..5]);
    try std.testing.expectEqual(sender_addr.port, from.port);
}

test "datagram truncated to buffer, rest discarded" {
    const receiver = sys.socket(sys.AF.INET, sys.SOCK.DGRAM, 0);
    try std.testing.expect(receiver >= 0);
    defer _ = sys.close(receiver);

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

    try std.testing.expectEqual(4, sys.sendto(sender, "abcd", 4, 0, &addr, len));
    try std.testing.expectEqual(2, sys.sendto(sender, "ef", 2, 0, &addr, len));

    // blocking socket: recvfrom waits for the datagram, no kqueue needed.
    // returns the bytes copied, not the datagram's size, and no error.
    var small: [2]u8 = undefined;
    try std.testing.expectEqual(2, sys.recvfrom(receiver, &small, small.len, 0, null, null));
    try std.testing.expectEqualStrings("ab", &small);

    // "cd" is gone: the next read is the next datagram.
    var buf: [16]u8 = undefined;
    try std.testing.expectEqual(2, sys.recvfrom(receiver, &buf, buf.len, 0, null, null));
    try std.testing.expectEqualStrings("ef", buf[0..2]);
}

test "still writable after many sends" {
    if (!stress) return error.SkipZigTest;

    const receiver = sys.socket(sys.AF.INET, sys.SOCK.DGRAM, 0);
    try std.testing.expect(receiver >= 0);
    defer _ = sys.close(receiver);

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
    // a full buffer would fail with EAGAIN instead of blocking.
    const flags = sys.fcntl(sender, sys.F.GETFL);
    try std.testing.expectEqual(0, sys.fcntl(sender, sys.F.SETFL, flags | sys.O.NONBLOCK));

    const kq = sys.kqueue();
    defer _ = sys.close(kq);

    const add = [_]sys.Kevent{.{
        .ident = @intCast(sender),
        .filter = sys.WRITE.FILTER,
        .flags = sys.EV.ADD,
        .fflags = 0,
        .data = 0,
        .udata = null,
    }};
    try std.testing.expectEqual(0, sys.kevent(kq, &add, add.len, null, 0, null));

    const now: sys.Timespec = .{ .sec = 0, .nsec = 0 };
    var events: [1]sys.Kevent = undefined;
    try std.testing.expectEqual(1, sys.kevent(kq, null, 0, &events, events.len, &now));
    // for WRITE, data is the free space in the send buffer.
    const space = events[0].data;

    // far more than fits in the send buffer, and nobody reads it.
    const payload: [1200]u8 = @splat(1);
    const sends = 1000;
    try std.testing.expect(space < payload.len * sends);
    for (0..sends) |_| {
        try std.testing.expectEqual(1200, sys.sendto(sender, &payload, payload.len, 0, &addr, len));
    }

    // UDP does not keep datagrams in the send buffer, so WRITE never tells when to retry a send.
    try std.testing.expectEqual(1, sys.kevent(kq, null, 0, &events, events.len, &now));
    try std.testing.expectEqual(space, events[0].data);
}
