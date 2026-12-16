const Event = @import("Event.zig").Event;
const EventCallback = @import("Event.zig").EventCallback;

const EventQueue = @This();

vtable: *const VTable,

pub const Error = error{Unexpected};

pub const VTable = struct {
    wait: *const fn (self: *EventQueue, events: []Event, timeoutMs: ?u32) Error!usize,
    wake: *const fn (self: *EventQueue) Error!void,
    unregister: *const fn (self: *EventQueue, callback: *EventCallback) void,
};

/// Returns how many `events` were filled. A null timeout waits forever, 0 does not wait.
/// A signal can end the wait early, with 0 events.
pub fn wait(self: *EventQueue, events: []Event, timeoutMs: ?u32) Error!usize {
    return self.vtable.wait(self, events, timeoutMs);
}

/// Makes a sleeping `wait` return, or the next one if none is sleeping. Safe to call from another thread.
/// The wake takes a slot in `events`, with a callback that does nothing.
pub fn wake(self: *EventQueue) Error!void {
    return self.vtable.wake(self);
}

/// Events that `wait` already returned will no longer reach `callback`.
pub fn unregister(self: *EventQueue, callback: *EventCallback) void {
    self.vtable.unregister(self, callback);
}
