const utils = @import("../../lib/darwin/utils.zig");
const Event = @import("../../lib/event/Event.zig");
const EventSource = @import("../../lib/event/EventSource.zig");

pub const sys = @import("../../lib/darwin/sys.zig");
pub const EventQueue = @import("../../lib/darwin/EventQueue.zig");
pub const TcpListener = @import("../../lib/darwin/TcpListener.zig");
pub const TcpSocket = @import("../../lib/darwin/TcpSocket.zig");
pub const UdpSocket = @import("../../lib/darwin/UdpSocket.zig");

/// The option for the idle time of keepalive. Each platform has its own name for it.
pub const keepIdle = sys.TCP.KEEPALIVE;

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
