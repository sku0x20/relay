const Event = @import("Event.zig").Event;
const EventSource = @import("EventSource.zig");
const EventQueue = @import("EventQueue.zig");
const RemoveCallback = @import("RemoveCallback.zig");
const implement = @import("../polymorphism/implement.zig").implement;
const upcast = @import("../polymorphism/upcast.zig").upcast;

const EventLoop = @This();

queue: *EventQueue,
stopped: bool = false,
removeCallback: RemoveCallback = implement(EventLoop, RemoveCallback),
// Events from the last `wait` that have not been handled yet.
batch: []Event = &.{},

/// `queue` is a pointer to an `EventQueue`, or to a struct that implements it.
/// The queue keeps a pointer to the loop from the first wait on, so the loop may not move after that.
pub fn init(queue: anytype) EventLoop {
    return .{ .queue = upcast(EventQueue, queue) };
}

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
    const n = try self.queue.wait(&events, timeoutMs, self);
    self.batch = events[0..n];
    while (self.batch.len > 0) {
        const event = &self.batch[0];
        self.batch = self.batch[1..];
        event.source().onEvent(event);
    }
}

pub fn onRemove(self: *EventLoop, source: *const EventSource) void {
    var i: usize = 0;
    while (i < self.batch.len) {
        if (self.batch[i].source() != source) {
            i += 1;
            continue;
        }
        // The order of events does not matter, so the last one fills the gap. It is checked next, because `i` stays.
        self.batch[i] = self.batch[self.batch.len - 1];
        self.batch.len -= 1;
    }
}
