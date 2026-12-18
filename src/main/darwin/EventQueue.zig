const sys = @import("sys.zig");
const Event = @import("../event/Event.zig").Event;
const EventCallback = @import("../event/Event.zig").EventCallback;
const EventQueue = @import("../event/EventQueue.zig");
const EventSource = @import("../event/EventSource.zig");
const downcast = @import("../polymorphism/downcast.zig").downcast;
const implement = @import("../polymorphism/implement.zig").implement;
const RemoveCallback = @import("../event/RemoveCallback.zig");

const DarwinEventQueue = @This();

kq: i32,
eventQueue: EventQueue = .{ .vtable = &vtable },
removeCallback: ?*RemoveCallback = null,

const vtable = implement(DarwinEventQueue, "eventQueue");

// The loop calls this for a wake event. It does nothing, because the wake only had to end the wait.
// All queues share this one, because it uses no data from the queue.
const Waker = struct {
    callback: EventCallback = .{ .vtable = &implement(Waker, "callback") },

    pub fn onEvent(_: *Waker, _: *const Event) void {}
};

var waker: Waker = .{};

pub fn init() !DarwinEventQueue {
    const kq = sys.kqueue();
    if (kq == -1) return error.Unexpected;
    return .{ .kq = kq };
}

/// Gets the macOS queue that `eventQueue` is a field of. Nothing checks that it really is one,
/// but macOS sockets are only ever used with a macOS queue.
pub fn from(eventQueue: *EventQueue) *DarwinEventQueue {
    return downcast(DarwinEventQueue, "eventQueue", eventQueue);
}

/// If a signal interrupts kevent, this returns 0 events instead of an error, so that the loop keeps running.
/// This means it can return 0 before the timeout is up.
pub fn wait(self: *DarwinEventQueue, events: []Event, timeoutMs: ?u32, removeCallback: *RemoveCallback) EventQueue.Error!usize {
    self.removeCallback = removeCallback;

    var timeout: sys.Timespec = undefined;
    if (timeoutMs) |ms| timeout = .{ .sec = ms / 1000, .nsec = (ms % 1000) * 1_000_000 };

    const n = sys.kevent(self.kq, null, 0, @ptrCast(events.ptr), @intCast(events.len), if (timeoutMs == null) null else &timeout);
    return switch (sys.errno(n)) {
        .SUCCESS => @intCast(n),
        .INTR => 0,
        else => error.Unexpected,
    };
}

pub fn wake(self: *const DarwinEventQueue) EventQueue.Error!void {
    const changes = [_]sys.Kevent{.{
        .ident = 0,
        .filter = sys.USER.FILTER,
        // Without CLEAR the event stays ready and every later wait returns at once.
        .flags = sys.EV.ADD | sys.EV.CLEAR,
        .fflags = sys.USER.TRIGGER,
        .data = 0,
        .udata = &waker.callback,
    }};
    if (sys.kevent(self.kq, &changes, changes.len, null, 0, null) == -1) return error.Unexpected;
}

pub fn register(self: *DarwinEventQueue, source: *EventSource) EventQueue.Error!void {
    try source.add(&self.eventQueue);
}

pub fn unregister(self: *DarwinEventQueue, source: *EventSource) void {
    source.remove(&self.eventQueue);
    // Null until the first `wait`, when there are no events to remove yet.
    const removeCallback = self.removeCallback orelse return;
    removeCallback.onRemove(&source.callback);
}

pub fn close(self: *DarwinEventQueue) !void {
    if (sys.close(self.kq) == -1) return error.Unexpected;
}
