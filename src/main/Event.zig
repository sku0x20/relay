// Each platform casts this to its own event type.
pub const Event = opaque {};

pub const EventCallback = struct {
    onEvent: *const fn (self: *EventCallback, event: *const Event) void,
};
