const Event = @import("Event.zig").Event;
const EventQueue = @import("EventQueue.zig");
const upcast = @import("../polymorphism/upcast.zig").upcast;

const EventSource = @This();

vtable: *const VTable,

pub const VTable = struct {
    add: *const fn (self: *EventSource, queue: *EventQueue) EventQueue.Error!void,
    remove: *const fn (self: *EventSource, queue: *EventQueue) void,
    onEvent: *const fn (self: *EventSource, event: *const Event) void,
};

/// Only the queue calls this, from `register`. The source tells the kernel which events it wants,
/// because the queue does not know what kind of source it is.
/// It must also give the kernel a pointer to itself (`udata` on macOS, `data` on Linux), because the loop calls the source
/// of every event without checking that there is one.
/// `queue` is a pointer to an `EventQueue`, or to a struct that implements it.
pub fn add(self: *EventSource, queue: anytype) EventQueue.Error!void {
    return self.vtable.add(self, upcast(EventQueue, queue));
}

/// Only the queue calls this, from `unregister`. The source tells the kernel to stop reporting it.
/// Takes the same pointers as `add`.
pub fn remove(self: *EventSource, queue: anytype) void {
    self.vtable.remove(self, upcast(EventQueue, queue));
}

pub fn onEvent(self: *EventSource, event: *const Event) void {
    self.vtable.onEvent(self, event);
}
