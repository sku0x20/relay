const Event = @import("Event.zig").Event;
const EventSource = @import("EventSource.zig");
const RemoveCallback = @import("RemoveCallback.zig");
const upcast = @import("../polymorphism/upcast.zig").upcast;

const EventQueue = @This();

vtable: *const VTable,

pub const Error = error{Unexpected};

pub const VTable = struct {
    wait: *const fn (self: *EventQueue, events: []Event, timeoutMs: ?u32, removeCallback: *RemoveCallback) Error!usize,
    wake: *const fn (self: *EventQueue) Error!void,
    register: *const fn (self: *EventQueue, source: *EventSource) Error!void,
    unregister: *const fn (self: *EventQueue, source: *EventSource) void,
};

/// Returns how many `events` were filled. A null timeout waits forever, 0 does not wait.
/// A signal can end the wait early, with 0 events.
/// `removeCallback` is a pointer to a `RemoveCallback`, or to a struct that implements it.
/// The queue keeps it for `unregister` to call, so it must stay valid as long as the queue is used.
pub fn wait(self: *EventQueue, events: []Event, timeoutMs: ?u32, removeCallback: anytype) Error!usize {
    return self.vtable.wait(self, events, timeoutMs, upcast(RemoveCallback, removeCallback));
}

/// Makes a sleeping `wait` return, or the next one if none is sleeping. Safe to call from another thread.
/// The wake takes a slot in `events`, as an event whose source does nothing.
pub fn wake(self: *EventQueue) Error!void {
    return self.vtable.wake(self);
}

/// `source` is a pointer to an `EventSource`, or to a struct that implements it.
/// The kernel keeps a pointer to it, so it may not move until it is unregistered.
/// The source may keep a pointer to the queue, so unregister or close the source before closing the queue.
pub fn register(self: *EventQueue, source: anytype) Error!void {
    return self.vtable.register(self, upcast(EventSource, source));
}

/// Stops the kernel from reporting `source`, then asks the caller of `wait`, through its `removeCallback`,
/// to drop the events it still has for it. Takes the same pointers as `register`.
pub fn unregister(self: *EventQueue, source: anytype) void {
    self.vtable.unregister(self, upcast(EventSource, source));
}
