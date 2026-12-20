const sys = @import("sys.zig");
const LinuxEventQueue = @import("EventQueue.zig");
const Event = @import("../event/Event.zig");
const EventQueue = @import("../event/EventQueue.zig");
const EventSource = @import("../event/EventSource.zig");
const downcast = @import("../polymorphism/downcast.zig").downcast;
const SocketAddress = @import("../SocketAddress.zig");

pub inline fn toEvent(epollEvent: *const sys.EpollEvent) *const Event {
    return @ptrCast(epollEvent);
}

pub inline fn toEpollEvent(event: *const Event) *const sys.EpollEvent {
    return @ptrCast(event);
}

/// Asks for the read event of `fd`. The loop calls `source` for it.
pub fn addRead(queue: *EventQueue, fd: i32, source: *EventSource) EventQueue.Error!void {
    try changeEvents(queue, fd, source, 0, sys.EPOLL.IN);
}

/// Asks for the events `new` instead of `old`, because epoll has one registration for each FD. 0 means none.
pub fn changeEvents(queue: *EventQueue, fd: i32, source: *EventSource, old: u32, new: u32) EventQueue.Error!void {
    if (old == new) return;
    // epoll reports a broken connection even when no events are asked for. Nobody would handle that and the loop
    // would spin, so an FD without events is taken out completely.
    const operation = if (old == 0) sys.EPOLL.CTL_ADD else if (new == 0) sys.EPOLL.CTL_DEL else sys.EPOLL.CTL_MOD;
    const event: sys.EpollEvent = .{ .events = new, .data = @intFromPtr(source) };
    if (sys.epoll_ctl(epfdOf(queue), operation, fd, &event) == -1) return error.Unexpected;
}

/// Stops all events of `fd`.
pub fn remove(queue: *EventQueue, fd: i32) void {
    _ = sys.epoll_ctl(epfdOf(queue), sys.EPOLL.CTL_DEL, fd, null);
}

fn epfdOf(queue: *EventQueue) i32 {
    // Safe, because Linux sockets are only ever used with a Linux queue.
    return downcast(LinuxEventQueue, queue).epfd;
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
        .NFILE, .MFILE => error.NoFds,
        .PIPE => error.Pipe,
        .ADDRINUSE => error.AddrInUse,
        .CONNRESET => error.ConnReset,
        .NOBUFS => error.NoBufs,
        .TIMEDOUT => error.TimedOut,
        else => error.Unexpected,
    };
}
