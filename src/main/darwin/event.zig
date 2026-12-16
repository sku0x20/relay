const sys = @import("sys.zig");
const utils = @import("utils.zig");
const CommonEvent = @import("../event/Event.zig").Event;
const EventCallback = @import("../event/Event.zig").EventCallback;

pub const Event = sys.Kevent;

// Never null: every kevent is registered with its EventCallback as udata.
pub inline fn callback(event: *const CommonEvent) *EventCallback {
    return @ptrCast(@alignCast(utils.toKevent(event).udata.?));
}
