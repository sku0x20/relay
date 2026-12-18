const EventSource = @import("EventSource.zig");

const RemoveCallback = @This();

vtable: *const VTable,

pub const VTable = struct {
    onRemove: *const fn (self: *RemoveCallback, source: *const EventSource) void,
};

pub fn onRemove(self: *RemoveCallback, source: *const EventSource) void {
    self.vtable.onRemove(self, source);
}
