const Event = @import("Event.zig").Event;
const EventCallback = @import("Event.zig").EventCallback;
const RemoveCallback = @import("RemoveCallback.zig");

const EventQueue = @This();

vtable: *const VTable,

pub const Error = error{Unexpected};

pub const VTable = struct {
    wait: *const fn (self: *EventQueue, events: []Event, timeoutMs: ?u32, removeCallback: *RemoveCallback) Error!usize,
    wake: *const fn (self: *EventQueue) Error!void,
    unregister: *const fn (self: *EventQueue, callback: *const EventCallback) void,
};

/// Returns how many `events` were filled. A null timeout waits forever, 0 does not wait.
/// A signal can end the wait early, with 0 events.
/// The queue keeps `removeCallback` for `unregister` to call, so it must stay valid as long as the queue is used.
pub fn wait(self: *EventQueue, events: []Event, timeoutMs: ?u32, removeCallback: *RemoveCallback) Error!usize {
    return self.vtable.wait(self, events, timeoutMs, removeCallback);
}

/// Makes a sleeping `wait` return, or the next one if none is sleeping. Safe to call from another thread.
/// The wake takes a slot in `events`, with a callback that does nothing.
pub fn wake(self: *EventQueue) Error!void {
    return self.vtable.wake(self);
}

/// Asks the caller of `wait`, through its `removeCallback`, to drop the events it still has for `callback`.
pub fn unregister(self: *EventQueue, callback: *const EventCallback) void {
    self.vtable.unregister(self, callback);
}
