const sys = @import("sys.zig");
const Event = @import("../event/Event.zig").Event;

pub inline fn toEvent(kevent: *const sys.Kevent) *const Event {
    return @ptrCast(kevent);
}

pub inline fn toKevent(event: *const Event) *const sys.Kevent {
    return @ptrCast(@alignCast(event));
}
