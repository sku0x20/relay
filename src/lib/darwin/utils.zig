const sys = @import("sys.zig");
const Event = @import("../event/Event.zig");
const SocketAddress = @import("../SocketAddress.zig");

pub inline fn toEvent(kevent: *const sys.Kevent) *const Event {
    return @ptrCast(kevent);
}

pub inline fn toKevent(event: *const Event) *const sys.Kevent {
    return @ptrCast(event);
}

pub fn setNonblocking(fd: i32) !void {
    const flags = sys.fcntl(fd, sys.F.GETFL);
    try check(flags);
    try check(sys.fcntl(fd, sys.F.SETFL, flags | sys.O.NONBLOCK));
}

pub inline fn toSockaddr(address: SocketAddress) sys.SockaddrIn {
    return .{
        .port = @byteSwap(address.port),
        .addr = @byteSwap(address.addr),
    };
}

pub inline fn fromSockaddr(addr: sys.SockaddrIn) SocketAddress {
    return .{
        .addr = @byteSwap(addr.addr),
        .port = @byteSwap(addr.port),
    };
}

pub fn check(rc: anytype) !void {
    return switch (sys.errno(rc)) {
        .SUCCESS => {},
        .NOENT => error.NoEnt,
        .INTR => error.Intr,
        .BADF => error.BadF,
        .PIPE => error.Pipe,
        .AGAIN => error.Again,
        .ADDRINUSE => error.AddrInUse,
        .CONNRESET => error.ConnReset,
        .NOBUFS => error.NoBufs,
        _ => error.Unexpected,
    };
}
