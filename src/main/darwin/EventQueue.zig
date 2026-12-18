const sys = @import("sys.zig");
const Event = @import("../event/Event.zig").Event;
const EventCallback = @import("../event/Event.zig").EventCallback;
const EventQueue = @import("../event/EventQueue.zig");
const EventSource = @import("../event/EventSource.zig");
const RemoveCallback = @import("../event/RemoveCallback.zig");

const DarwinEventQueue = @This();

kq: i32,
eventQueue: EventQueue = .{ .vtable = &vtable },
removeCallback: ?*RemoveCallback = null,

const vtable: EventQueue.VTable = .{
    .wait = queueWait,
    .wake = queueWake,
    .register = queueRegister,
    .unregister = queueUnregister,
};

// The loop calls this for a wake event. It does nothing, because the wake only had to end the wait.
// All queues share this one, because it uses no data from the queue.
var wakeCallback: EventCallback = .{ .onEvent = ignore };

pub fn init() !DarwinEventQueue {
    const kq = sys.kqueue();
    if (kq == -1) return error.Unexpected;
    return .{ .kq = kq };
}

/// Gets the macOS queue that `eventQueue` is a field of. Nothing checks that it really is one,
/// but macOS sockets are only ever used with a macOS queue.
pub fn from(eventQueue: *EventQueue) *DarwinEventQueue {
    return @fieldParentPtr("eventQueue", eventQueue);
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
        .udata = &wakeCallback,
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
    removeCallback.onRemove(removeCallback, &source.callback);
}

pub fn close(self: *DarwinEventQueue) !void {
    if (sys.close(self.kq) == -1) return error.Unexpected;
}

fn queueWait(eventQueue: *EventQueue, events: []Event, timeoutMs: ?u32, removeCallback: *RemoveCallback) EventQueue.Error!usize {
    return from(eventQueue).wait(events, timeoutMs, removeCallback);
}

fn queueWake(eventQueue: *EventQueue) EventQueue.Error!void {
    return from(eventQueue).wake();
}

fn queueRegister(eventQueue: *EventQueue, source: *EventSource) EventQueue.Error!void {
    return from(eventQueue).register(source);
}

fn queueUnregister(eventQueue: *EventQueue, source: *EventSource) void {
    from(eventQueue).unregister(source);
}

fn ignore(_: *EventCallback, _: *const Event) void {}
