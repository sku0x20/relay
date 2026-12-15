const Event = @import("Event.zig").Event;

const Callback = @This();

onEvent: *const fn (self: *Callback, event: *const Event) void,
