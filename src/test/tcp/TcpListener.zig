const std = @import("std");
const testing = std.testing;
const platform = @import("../platform.zig").platform;
const utils = @import("utils.zig");

const TcpListener = platform.TcpListener;
const TcpSocket = platform.TcpSocket;

test "Again when nobody connected" {
    var listener = try TcpListener.init(utils.localhost);
    defer listener.close() catch {};

    var socket: TcpSocket = .{};
    try testing.expectError(error.Again, listener.accept(&socket.tcpSocket));
}

test "accepts connected client" {
    var listener = try TcpListener.init(utils.localhost);
    defer listener.close() catch {};

    const client = try utils.connect(listener.address);
    defer _ = platform.sys.close(client);

    var socket: TcpSocket = .{};
    try utils.acceptWait(&listener, &socket);
    defer socket.deinit();
}
