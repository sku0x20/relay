const sys = @import("sys.zig");
const utils = @import("utils.zig");
const CommonEvent = @import("../event/Event.zig").Event;
const EventSource = @import("../event/EventSource.zig");

pub const Event = sys.EpollEvent;

// Never 0: everything that adds an FD must set a pointer to its EventSource as data.
pub inline fn source(event: *const CommonEvent) *EventSource {
    return @ptrFromInt(utils.toEpollEvent(event).data);
}
