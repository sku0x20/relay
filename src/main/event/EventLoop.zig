const Event = @import("Event.zig").Event;
const EventQueue = @import("EventQueue.zig");

const EventLoop = @This();

queue: *EventQueue,

/// Waits once and calls the callback of every ready event. A null timeout waits forever, 0 does not wait.
pub fn runOnce(self: *EventLoop, timeoutMs: ?u32) EventQueue.Error!void {
    var events: [64]Event = undefined;
    const n = try self.queue.wait(&events, timeoutMs);
    for (events[0..n]) |*event| {
        const callback = event.callback();
        callback.onEvent(callback, event);
    }
}
