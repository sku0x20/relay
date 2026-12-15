// Each platform casts this to its own event type.
pub const Event = opaque {
    pub const Callback = struct {
        onEvent: *const fn (self: *Callback, event: *const Event) void,
    };
};
