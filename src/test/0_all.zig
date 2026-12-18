// Lists every test file in src/test so they get compiled and run.

const builtin = @import("builtin");

comptime {
    _ = @import("event/EventLoop.zig");
    _ = @import("event/EventQueue.zig");
    _ = @import("main.zig");
    _ = @import("polymorphism/downcast.zig");
    _ = @import("polymorphism/implement.zig");
    _ = @import("polymorphism/upcast.zig");
    if (builtin.os.tag == .linux) {
        _ = @import("linux/0_all.zig");
    }
    if (builtin.os.tag.isDarwin()) {
        _ = @import("darwin/0_all.zig");

        // Shared by all platforms, but only macOS has a UdpSocket so far.
        _ = @import("udp/UdpSocket.zig");
        _ = @import("udp/UdpSocketQueue.zig");
    }
}
