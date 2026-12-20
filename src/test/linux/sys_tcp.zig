const std = @import("std");
const sys = @import("../../lib/linux/sys.zig");

// A nonblocking listener with one client waiting to be accepted.
fn listenWithClient(client: *c_int) !c_int {
    const listener = sys.socket(sys.AF.INET, sys.SOCK.STREAM | sys.SOCK.NONBLOCK, 0);
    try std.testing.expect(listener >= 0);
    errdefer _ = sys.close(listener);

    // port 0: the kernel picks a free one.
    var addr: sys.SockaddrIn = .{
        .port = 0,
        .addr = std.mem.nativeToBig(u32, sys.INADDR.LOOPBACK),
    };
    var len: u32 = @sizeOf(sys.SockaddrIn);
    try std.testing.expectEqual(0, sys.bind(listener, &addr, len));
    try std.testing.expectEqual(0, sys.listen(listener, sys.BACKLOG_MAX));
    try std.testing.expectEqual(0, sys.getsockname(listener, &addr, &len));

    client.* = sys.socket(sys.AF.INET, sys.SOCK.STREAM, 0);
    try std.testing.expect(client.* >= 0);
    errdefer _ = sys.close(client.*);
    try std.testing.expectEqual(0, sys.connect(client.*, &addr, len));

    // the client can be connected a moment before the listener has the connection.
    const ep = sys.epoll_create1(0);
    defer _ = sys.close(ep);
    try std.testing.expectEqual(0, sys.epoll_ctl(ep, sys.EPOLL.CTL_ADD, listener, &.{ .events = sys.EPOLL.IN, .data = 0 }));
    var events: [1]sys.EpollEvent = undefined;
    try std.testing.expectEqual(1, sys.epoll_wait(ep, &events, events.len, 1000));
    return listener;
}

// macOS copies it from the listener.
test "accept does not copy NONBLOCK" {
    var client: c_int = undefined;
    const listener = try listenWithClient(&client);
    defer _ = sys.close(listener);
    defer _ = sys.close(client);

    const conn = sys.accept(listener, null, null);
    try std.testing.expect(conn >= 0);
    defer _ = sys.close(conn);

    try std.testing.expectEqual(0, sys.fcntl(conn, sys.F.GETFL) & sys.O.NONBLOCK);
}

test "accept4 sets NONBLOCK" {
    var client: c_int = undefined;
    const listener = try listenWithClient(&client);
    defer _ = sys.close(listener);
    defer _ = sys.close(client);

    const conn = sys.accept4(listener, null, null, sys.SOCK.NONBLOCK);
    try std.testing.expect(conn >= 0);
    defer _ = sys.close(conn);

    try std.testing.expectEqual(sys.O.NONBLOCK, sys.fcntl(conn, sys.F.GETFL) & sys.O.NONBLOCK);
}
