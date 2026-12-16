const sys = @import("sys.zig");
const Event = @import("../event/Event.zig").Event;
const EventQueue = @import("../event/EventQueue.zig");

const DarwinEventQueue = @This();

kq: i32,
eventQueue: EventQueue = .{ .vtable = &vtable },

const vtable: EventQueue.VTable = .{ .wait = queueWait };

pub fn init() !DarwinEventQueue {
    const kq = sys.kqueue();
    if (kq == -1) return error.Unexpected;
    return .{ .kq = kq };
}

pub fn wait(self: *const DarwinEventQueue, events: []Event, timeoutMs: ?u32) EventQueue.Error!usize {
    var timeout: sys.Timespec = undefined;
    if (timeoutMs) |ms| timeout = .{ .sec = ms / 1000, .nsec = (ms % 1000) * 1_000_000 };

    const n = sys.kevent(self.kq, null, 0, @ptrCast(events.ptr), @intCast(events.len), if (timeoutMs == null) null else &timeout);
    if (n == -1) return error.Unexpected;
    return @intCast(n);
}

pub fn close(self: *const DarwinEventQueue) !void {
    if (sys.close(self.kq) == -1) return error.Unexpected;
}

fn queueWait(eventQueue: *EventQueue, events: []Event, timeoutMs: ?u32) EventQueue.Error!usize {
    const self: *DarwinEventQueue = @fieldParentPtr("eventQueue", eventQueue);
    return self.wait(events, timeoutMs);
}
