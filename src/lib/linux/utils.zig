const sys = @import("sys.zig");
const Event = @import("../event/Event.zig");
const SocketAddress = @import("../SocketAddress.zig");

pub inline fn toEvent(epollEvent: *const sys.EpollEvent) *const Event {
    return @ptrCast(epollEvent);
}

pub inline fn toEpollEvent(event: *const Event) *const sys.EpollEvent {
    return @ptrCast(event);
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
        .AGAIN => error.Again,
        .PIPE => error.Pipe,
        .ADDRINUSE => error.AddrInUse,
        .CONNRESET => error.ConnReset,
        .NOBUFS => error.NoBufs,
        .TIMEDOUT => error.TimedOut,
        else => error.Unexpected,
    };
}
