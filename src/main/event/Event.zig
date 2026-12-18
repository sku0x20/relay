const native = @import("../platform.zig").event;
const EventSource = @import("EventSource.zig");

// Same size and alignment as the platform's event, so the kernel can fill a `[]Event` directly.
pub const Event = struct {
    data: [@sizeOf(native.Event)]u8 align(@alignOf(native.Event)),

    /// Null for a wake, which only ends the wait and has nothing to handle.
    pub inline fn source(self: *const Event) ?*EventSource {
        return native.source(self);
    }
};
