const Event = @import("Event.zig").Event;
const EventQueue = @import("EventQueue.zig");

const EventLoop = @This();

queue: *EventQueue,
stopped: bool = false,

/// Runs until `stop` is called. A stopped loop stays stopped: running it again returns at once.
pub fn run(self: *EventLoop) EventQueue.Error!void {
    while (!@atomicLoad(bool, &self.stopped, .acquire)) try self.runOnce(null);
}

/// Safe to call from a callback or another thread. Events already being handled are finished first.
pub fn stop(self: *EventLoop) EventQueue.Error!void {
    @atomicStore(bool, &self.stopped, true, .release);
    // `run` cannot see the flag while asleep in `wait`.
    try self.queue.wake();
}

/// Waits once and calls the callback of every ready event. A null timeout waits forever, 0 does not wait.
pub fn runOnce(self: *EventLoop, timeoutMs: ?u32) EventQueue.Error!void {
    var events: [64]Event = undefined;
    const n = try self.queue.wait(&events, timeoutMs);
    for (events[0..n]) |*event| {
        const callback = event.callback();
        callback.onEvent(callback, event);
    }
}
