const Event = @import("Event.zig").Event;
const EventCallback = @import("Event.zig").EventCallback;
const EventQueue = @import("EventQueue.zig");
const RemoveCallback = @import("RemoveCallback.zig");

const EventLoop = @This();

queue: *EventQueue,
stopped: bool = false,
removeCallback: RemoveCallback = .{ .onRemove = onRemove },
// Events from the last `wait` whose callbacks have not been called yet.
batch: []Event = &.{},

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
    const n = try self.queue.wait(&events, timeoutMs, &self.removeCallback);
    self.batch = events[0..n];
    while (self.batch.len > 0) {
        const event = &self.batch[0];
        self.batch = self.batch[1..];
        const callback = event.callback();
        callback.onEvent(callback, event);
    }
}

fn onRemove(removeCallback: *RemoveCallback, callback: *const EventCallback) void {
    const self: *EventLoop = @fieldParentPtr("removeCallback", removeCallback);
    var i: usize = 0;
    while (i < self.batch.len) {
        if (self.batch[i].callback() != callback) {
            i += 1;
            continue;
        }
        // The order of events does not matter, so the last one fills the gap. It is checked next, because `i` stays.
        self.batch[i] = self.batch[self.batch.len - 1];
        self.batch.len -= 1;
    }
}
