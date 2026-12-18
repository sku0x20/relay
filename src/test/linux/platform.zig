const utils = @import("../../main/linux/utils.zig");
const Event = @import("../../main/event/Event.zig").Event;
const EventSource = @import("../../main/event/EventSource.zig");

pub const sys = @import("../../main/linux/sys.zig");
pub const EventQueue = @import("../../main/linux/EventQueue.zig");
pub const UdpSocket = @import("../../main/linux/UdpSocket.zig");

/// An event as the kernel would report it for `source`, for tests without a real queue.
pub fn eventOf(source: *EventSource) Event {
    return utils.toEvent(&.{ .events = 0, .data = @intFromPtr(source) }).*;
}
