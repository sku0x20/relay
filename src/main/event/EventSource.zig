const EventCallback = @import("Event.zig").EventCallback;
const EventQueue = @import("EventQueue.zig");

const EventSource = @This();

vtable: *const VTable,
callback: EventCallback,

pub const VTable = struct {
    add: *const fn (self: *EventSource, queue: *EventQueue) EventQueue.Error!void,
    remove: *const fn (self: *EventSource, queue: *EventQueue) void,
};

/// Only the queue calls this, from `register`. The source tells the kernel which events it wants,
/// because the queue does not know what kind of source it is.
pub fn add(self: *EventSource, queue: *EventQueue) EventQueue.Error!void {
    return self.vtable.add(self, queue);
}

/// Only the queue calls this, from `unregister`. The source tells the kernel to stop reporting it.
pub fn remove(self: *EventSource, queue: *EventQueue) void {
    self.vtable.remove(self, queue);
}
