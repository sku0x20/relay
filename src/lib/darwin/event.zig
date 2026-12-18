const sys = @import("sys.zig");
const utils = @import("utils.zig");
const CommonEvent = @import("../event/Event.zig");
const EventSource = @import("../event/EventSource.zig");

pub const Event = sys.Kevent;

// Never null: everything that adds a kevent must set its EventSource as udata.
pub inline fn source(event: *const CommonEvent) *EventSource {
    return @ptrCast(@alignCast(utils.toKevent(event).udata.?));
}
