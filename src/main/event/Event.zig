const native = @import("../platform.zig").event;

// Same size and alignment as the platform's event, so the kernel can fill a `[]Event` directly.
pub const Event = struct {
    data: [@sizeOf(native.Event)]u8 align(@alignOf(native.Event)),

    pub inline fn callback(self: *const Event) *EventCallback {
        return native.callback(self);
    }
};

pub const EventCallback = struct {
    vtable: *const VTable,

    pub const VTable = struct {
        onEvent: *const fn (self: *EventCallback, event: *const Event) void,
    };

    pub fn onEvent(self: *EventCallback, event: *const Event) void {
        self.vtable.onEvent(self, event);
    }
};
