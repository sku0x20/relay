const sys = @import("sys.zig");
const Event = @import("../event/Event.zig").Event;

pub inline fn toEvent(epollEvent: *const sys.EpollEvent) *const Event {
    return @ptrCast(epollEvent);
}

pub inline fn toEpollEvent(event: *const Event) *const sys.EpollEvent {
    return @ptrCast(event);
}
