// Lists every test file in src/test/linux. Imported only on Linux.

comptime {
    _ = @import("sys_epoll.zig");
    _ = @import("sys_tcp.zig");
    _ = @import("sys_udp.zig");
}
