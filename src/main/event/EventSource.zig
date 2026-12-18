const Event = @import("Event.zig").Event;
const EventQueue = @import("EventQueue.zig");

const EventSource = @This();

vtable: *const VTable,

pub const VTable = struct {
    add: *const fn (self: *EventSource, queue: *EventQueue) EventQueue.Error!void,
    remove: *const fn (self: *EventSource, queue: *EventQueue) void,
    onEvent: *const fn (self: *EventSource, event: *const Event) void,
};

/// Only the queue calls this, from `register`. The source tells the kernel which events it wants,
/// because the queue does not know what kind of source it is.
/// It must also give the kernel a pointer to itself (`udata` on macOS), because the loop calls the source
/// of every event without checking that there is one.
pub fn add(self: *EventSource, queue: *EventQueue) EventQueue.Error!void {
    return self.vtable.add(self, queue);
}

/// Only the queue calls this, from `unregister`. The source tells the kernel to stop reporting it.
pub fn remove(self: *EventSource, queue: *EventQueue) void {
    self.vtable.remove(self, queue);
}

pub fn onEvent(self: *EventSource, event: *const Event) void {
    self.vtable.onEvent(self, event);
}
