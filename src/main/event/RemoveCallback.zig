const EventCallback = @import("Event.zig").EventCallback;

const RemoveCallback = @This();

onRemove: *const fn (self: *RemoveCallback, callback: *const EventCallback) void,
