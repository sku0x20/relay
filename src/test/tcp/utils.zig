const std = @import("std");
const testing = std.testing;
const platform = @import("../platform.zig").platform;
const sys = platform.sys;

const TcpListener = platform.TcpListener;
const TcpSocket = platform.TcpSocket;
const EventSource = @import("../../lib/event/EventSource.zig");
const RemoveCallback = @import("../../lib/event/RemoveCallback.zig");
const SocketAddress = @import("../../lib/SocketAddress.zig");
const implement = @import("../../lib/polymorphism/implement.zig").implement;

pub const localhost: SocketAddress = .{
    .addr = 0x7f000001,
    .port = 0,
};

/// Returns the FD of a blocking client, because `TcpSocket` cannot connect by itself yet.
pub fn connect(address: SocketAddress) !i32 {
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
pub fn acceptWait(listener: *TcpListener, socket: *TcpSocket) !void {
    for (0..100) |_| {
        if (listener.tcpListener.accept(socket)) |_| return else |err| if (err != error.Again) return err;
        try testing.io.sleep(.fromMilliseconds(1), .awake);
    }
    return error.Timeout;
}

/// An accepted socket, and the client at the other end of it.
pub const Pair = struct {
    socket: TcpSocket,
    client: i32,

    pub fn init() !Pair {
        var listener = try TcpListener.init(localhost);
        defer listener.deinit();

        const client = try connect(listener.address);
        errdefer _ = sys.close(client);

        var socket: TcpSocket = .{};
        try acceptWait(&listener, &socket);
        return .{ .socket = socket, .client = client };
    }
};

/// Remembers which source a queue asked to remove.
pub const Recorder = struct {
    callback: RemoveCallback = implement(Recorder, RemoveCallback),
    removed: ?*const EventSource = null,

    pub fn onRemove(self: *Recorder, source: *const EventSource) void {
        self.removed = source;
    }
};
