const utils = @import("../../main/darwin/utils.zig");
const Event = @import("../../main/event/Event.zig").Event;
const EventSource = @import("../../main/event/EventSource.zig");

pub const sys = @import("../../main/darwin/sys.zig");
pub const EventQueue = @import("../../main/darwin/EventQueue.zig");
pub const UdpSocket = @import("../../main/darwin/UdpSocket.zig");

/// An event as the kernel would report it for `source`, for tests without a real queue.
pub fn eventOf(source: *EventSource) Event {
    return utils.toEvent(&.{
        .ident = 0,
        .filter = 0,
        .flags = 0,
        .fflags = 0,
        .data = 0,
        .udata = source,
    }).*;
}
