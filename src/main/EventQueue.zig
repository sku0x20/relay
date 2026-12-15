const Event = @import("Event.zig").Event;

const EventQueue = @This();

vtable: *const VTable,

pub const Error = error{Unexpected};

pub const VTable = struct {
    wait: *const fn (self: *EventQueue, events: []*const Event, timeoutMs: ?u32) Error!usize,
};

// TODO: return events by value: these pointers are only valid until the next `wait`, which overwrites the events.

/// Returns how many `events` were filled. A null timeout waits forever, 0 does not wait.
pub fn wait(self: *EventQueue, events: []*const Event, timeoutMs: ?u32) Error!usize {
    return self.vtable.wait(self, events, timeoutMs);
}
