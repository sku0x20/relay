const utils = @import("../../lib/linux/utils.zig");
const Event = @import("../../lib/event/Event.zig");
const EventSource = @import("../../lib/event/EventSource.zig");

pub const sys = @import("../../lib/linux/sys.zig");
pub const EventQueue = @import("../../lib/linux/EventQueue.zig");
pub const TcpListener = @import("../../lib/linux/TcpListener.zig");
pub const TcpSocket = @import("../../lib/linux/TcpSocket.zig");
pub const UdpSocket = @import("../../lib/linux/UdpSocket.zig");

/// The option for the idle time of keepalive. Each platform has its own name for it.
pub const keepIdle = sys.TCP.KEEPIDLE;

/// An event as the kernel would report it for `source`, for tests without a real queue.
pub fn eventOf(source: *EventSource) Event {
    return utils.toEvent(&.{ .events = 0, .data = @intFromPtr(source) }).*;
}
