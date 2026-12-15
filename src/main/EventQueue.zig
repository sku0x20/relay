const Event = @import("Event.zig").Event;
const EventCallback = @import("Event.zig").EventCallback;

const EventQueue = @This();

vtable: *const VTable,

pub const Error = error{Unexpected};

pub const Ready = struct {
    callback: *EventCallback,
    // Owned by the queue: the following `next` overwrites it.
    event: *const Event,
};

pub const VTable = struct {
    next: *const fn (self: *EventQueue) Error!Ready,
};

/// Blocks until an event is ready.
pub fn next(self: *EventQueue) Error!Ready {
    return self.vtable.next(self);
}
