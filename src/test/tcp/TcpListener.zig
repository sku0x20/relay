const std = @import("std");
const testing = std.testing;
const platform = @import("../platform.zig").platform;
const sys = platform.sys;

const TcpListener = platform.TcpListener;
const SocketAddress = @import("../../lib/SocketAddress.zig");

const localhost: SocketAddress = .{
    .addr = 0x7f000001,
    .port = 0,
};

test "Again when nobody connected" {
    var listener = try TcpListener.init(localhost);
    defer listener.close() catch {};

    try testing.expectError(error.Again, listener.accept());
}

test "accepts connected client" {
    var listener = try TcpListener.init(localhost);
    defer listener.close() catch {};

    const client = try connect(listener.address);
    defer _ = sys.close(client);

    const connection = try acceptWait(&listener);
    defer _ = sys.close(connection);
}

fn connect(address: SocketAddress) !i32 {
    const client = sys.socket(sys.AF.INET, sys.SOCK.STREAM, 0);
    try testing.expect(client >= 0);
    errdefer _ = sys.close(client);

    const addr: sys.SockaddrIn = .{
        .port = std.mem.nativeToBig(u16, address.port),
        .addr = std.mem.nativeToBig(u32, address.addr),
    };
    try testing.expectEqual(0, sys.connect(client, &addr, @sizeOf(sys.SockaddrIn)));
    return client;
}

// The client can be connected a moment before the listener has the connection.
fn acceptWait(listener: *const TcpListener) !i32 {
    for (0..100) |_| {
        if (listener.accept()) |connection| return connection else |err| if (err != error.Again) return err;
        try testing.io.sleep(.fromMilliseconds(1), .awake);
    }
    return error.Timeout;
}
