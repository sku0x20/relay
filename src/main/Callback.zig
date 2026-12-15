const Callback = @This();

onEvent: *const fn (self: *Callback, event: Event) void,

pub const Event = struct {
    readable: bool = false,
    writable: bool = false,
};
