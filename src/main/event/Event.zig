const native = @import("../platform.zig").event;
const EventSource = @import("EventSource.zig");

// Same size and alignment as the platform's event, so the kernel can fill a `[]Event` directly.
pub const Event = struct {
    data: [@sizeOf(native.Event)]u8 align(@alignOf(native.Event)),

    /// Every event has a source, so that the loop can handle all of them the same way.
    pub inline fn source(self: *const Event) *EventSource {
        return native.source(self);
    }
};
