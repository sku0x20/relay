const sys = @import("sys.zig");
const Event = @import("../event/Event.zig").Event;
const EventQueue = @import("../event/EventQueue.zig");
const EventSource = @import("../event/EventSource.zig");
const implement = @import("../polymorphism/implement.zig").implement;
const RemoveCallback = @import("../event/RemoveCallback.zig");

const LinuxEventQueue = @This();

epfd: i32,
// epoll only reports FDs, so a wake needs one of its own.
wakeFd: i32,
eventQueue: EventQueue = implement(LinuxEventQueue, EventQueue),
removeCallback: ?*RemoveCallback = null,

// The source of a wake event. It does nothing, because the wake only had to end the wait.
// All queues share this one, because it uses no data from the queue.
const Waker = struct {
    source: EventSource = implement(Waker, EventSource),

    pub fn add(_: *Waker, _: *EventQueue) EventQueue.Error!void {}
    pub fn remove(_: *Waker, _: *EventQueue) void {}
    pub fn onEvent(_: *Waker, _: *const Event) void {}
};

var waker: Waker = .{};

pub fn init() !LinuxEventQueue {
    const epfd = sys.epoll_create1(0);
    if (epfd == -1) return error.Unexpected;
    errdefer _ = sys.close(epfd);

    const wakeFd = sys.eventfd(0, 0);
    if (wakeFd == -1) return error.Unexpected;
    errdefer _ = sys.close(wakeFd);

    const event: sys.EpollEvent = .{
        // With ET each write is reported once, so nobody has to read the eventfd to make it quiet again.
        .events = sys.EPOLL.IN | sys.EPOLL.ET,
        .data = @intFromPtr(&waker.source),
    };
    if (sys.epoll_ctl(epfd, sys.EPOLL.CTL_ADD, wakeFd, &event) == -1) return error.Unexpected;

    return .{ .epfd = epfd, .wakeFd = wakeFd };
}

/// If a signal interrupts epoll_wait, this returns 0 events instead of an error, so that the loop keeps running.
/// This means it can return 0 before the timeout is up.
pub fn wait(self: *LinuxEventQueue, events: []Event, timeoutMs: ?u32, removeCallback: *RemoveCallback) EventQueue.Error!usize {
    self.removeCallback = removeCallback;

    // epoll takes an i32, where -1 waits forever. A longer timeout ends early, after 24 days.
    const longest = 0x7fffffff;
    const timeout: i32 = if (timeoutMs) |ms| @intCast(@min(ms, longest)) else -1;

    const n = sys.epoll_wait(self.epfd, @ptrCast(events.ptr), @intCast(events.len), timeout);
    return switch (sys.errno(n)) {
        .SUCCESS => @intCast(n),
        .INTR => 0,
        else => error.Unexpected,
    };
}

pub fn wake(self: *const LinuxEventQueue) EventQueue.Error!void {
    const one: u64 = 1;
    if (sys.write(self.wakeFd, &one, @sizeOf(u64)) == -1) return error.Unexpected;
}

pub fn register(self: *LinuxEventQueue, source: *EventSource) EventQueue.Error!void {
    try source.add(self);
}

pub fn unregister(self: *LinuxEventQueue, source: *EventSource) void {
    source.remove(self);
    // Null until the first `wait`, when there are no events to remove yet.
    const removeCallback = self.removeCallback orelse return;
    removeCallback.onRemove(source);
}

pub fn close(self: *LinuxEventQueue) !void {
    const wakeClosed = sys.close(self.wakeFd);
    const epollClosed = sys.close(self.epfd);
    if (wakeClosed == -1 or epollClosed == -1) return error.Unexpected;
}
