const sys = @import("sys.zig");
const utils = @import("utils.zig");
const CommonEvent = @import("../event/Event.zig").Event;
const EventSource = @import("../event/EventSource.zig");

pub const Event = sys.Kevent;

pub inline fn source(event: *const CommonEvent) ?*EventSource {
    return @ptrCast(@alignCast(utils.toKevent(event).udata));
}
