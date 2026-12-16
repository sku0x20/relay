const sys = @import("sys.zig");
const Event = @import("../event/Event.zig").Event;
const EventCallback = @import("../event/Event.zig").EventCallback;
const EventQueue = @import("../event/EventQueue.zig");

const DarwinEventQueue = @This();

kq: i32,
eventQueue: EventQueue = .{ .vtable = &vtable },

const vtable: EventQueue.VTable = .{ .wait = queueWait, .wake = queueWake };

// The loop calls this for a wake event. There is nothing to do: the wake only had to end the wait.
// Not a field of the queue, because the kernel stores its address, and a field's address changes if the queue is moved.
var wakeCallback: EventCallback = .{ .onEvent = ignore };

pub fn init() !DarwinEventQueue {
    const kq = sys.kqueue();
    if (kq == -1) return error.Unexpected;
    return .{ .kq = kq };
}

pub fn wait(self: *const DarwinEventQueue, events: []Event, timeoutMs: ?u32) EventQueue.Error!usize {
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

pub fn close(self: *const DarwinEventQueue) !void {
    if (sys.close(self.kq) == -1) return error.Unexpected;
}

fn queueWait(eventQueue: *EventQueue, events: []Event, timeoutMs: ?u32) EventQueue.Error!usize {
    const self: *DarwinEventQueue = @fieldParentPtr("eventQueue", eventQueue);
    return self.wait(events, timeoutMs);
}

fn queueWake(eventQueue: *EventQueue) EventQueue.Error!void {
    const self: *DarwinEventQueue = @fieldParentPtr("eventQueue", eventQueue);
    return self.wake();
}

fn ignore(_: *EventCallback, _: *const Event) void {}
