const EventCallback = @import("Event.zig").EventCallback;

const RemoveCallback = @This();

vtable: *const VTable,

pub const VTable = struct {
    onRemove: *const fn (self: *RemoveCallback, callback: *const EventCallback) void,
};

pub fn onRemove(self: *RemoveCallback, callback: *const EventCallback) void {
    self.vtable.onRemove(self, callback);
}
