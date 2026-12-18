const EventSource = @import("EventSource.zig");
const upcast = @import("../polymorphism/upcast.zig").upcast;

const RemoveCallback = @This();

vtable: *const VTable,

pub const VTable = struct {
    onRemove: *const fn (self: *RemoveCallback, source: *const EventSource) void,
};

/// `source` is a pointer to an `EventSource`, or to a struct that implements it.
pub fn onRemove(self: *RemoveCallback, source: anytype) void {
    self.vtable.onRemove(self, upcast(EventSource, source));
}
