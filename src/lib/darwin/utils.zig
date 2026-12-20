const sys = @import("sys.zig");
const DarwinEventQueue = @import("EventQueue.zig");
const Event = @import("../event/Event.zig");
const EventQueue = @import("../event/EventQueue.zig");
const EventSource = @import("../event/EventSource.zig");
const downcast = @import("../polymorphism/downcast.zig").downcast;
const SocketAddress = @import("../SocketAddress.zig");

pub inline fn toEvent(kevent: *const sys.Kevent) *const Event {
    return @ptrCast(kevent);
}

pub inline fn toKevent(event: *const Event) *const sys.Kevent {
    return @ptrCast(event);
}

/// Adds or removes the read event of `fd`, depending on `flags`. The loop calls `source` for it.
pub fn changeRead(queue: *EventQueue, fd: i32, source: *EventSource, flags: u16) !void {
    try change(queue, fd, source, sys.READ.FILTER, flags);
}

/// The same as `changeRead`, for the write event.
pub fn changeWrite(queue: *EventQueue, fd: i32, source: *EventSource, flags: u16) !void {
    try change(queue, fd, source, sys.WRITE.FILTER, flags);
}

fn change(queue: *EventQueue, fd: i32, source: *EventSource, filter: i16, flags: u16) !void {
    const changes = [_]sys.Kevent{.{
        .ident = @intCast(fd),
        .filter = filter,
        .flags = flags,
        .fflags = 0,
        .data = 0,
        .udata = source,
    }};
    // Safe, because macOS sockets are only ever used with a macOS queue.
    const kq = downcast(DarwinEventQueue, queue).kq;
    try check(sys.kevent(kq, &changes, changes.len, null, 0, null));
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
        .NFILE, .MFILE => error.NoFds,
        .ADDRINUSE => error.AddrInUse,
        .CONNRESET => error.ConnReset,
        .NOBUFS => error.NoBufs,
        .TIMEDOUT => error.TimedOut,
        _ => error.Unexpected,
    };
}
