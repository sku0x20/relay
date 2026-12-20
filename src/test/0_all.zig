// Lists every test file in src/test so they get compiled and run.

const builtin = @import("builtin");

comptime {
    _ = @import("event/EventLoop.zig");
    _ = @import("event/EventQueue.zig");
    _ = @import("polymorphism/downcast.zig");
    _ = @import("polymorphism/implement.zig");
    _ = @import("polymorphism/upcast.zig");
    _ = @import("udp/UdpSocket.zig");
    _ = @import("udp/UdpSocketQueue.zig");
    if (builtin.os.tag == .linux) {
        _ = @import("linux/0_all.zig");
    }
    if (builtin.os.tag.isDarwin()) {
        _ = @import("darwin/0_all.zig");

        // Shared by all platforms, but only macOS has the implementations so far.
        _ = @import("tcp/TcpListener.zig");
        _ = @import("tcp/TcpListenerQueue.zig");
        _ = @import("tcp/TcpSocket.zig");
        _ = @import("tcp/TcpSocketQueue.zig");
    }
}
