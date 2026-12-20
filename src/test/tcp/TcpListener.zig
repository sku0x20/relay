const std = @import("std");
const testing = std.testing;
const platform = @import("../platform.zig").platform;
const sys = platform.sys;
const utils = @import("utils.zig");

const TcpListener = platform.TcpListener;
const TcpSocket = platform.TcpSocket;

test "Again when nobody connected" {
    var listener = try TcpListener.init(utils.localhost);
    defer listener.deinit();

    var socket: TcpSocket = .{};
    try testing.expectError(error.Again, listener.tcpListener.accept(&socket));
}

test "accepts connected client" {
    var listener = try TcpListener.init(utils.localhost);
    defer listener.deinit();

    const client = try utils.connect(listener.address);
    defer _ = sys.close(client);

    var socket: TcpSocket = .{};
    try utils.acceptWait(&listener, &socket);
    defer socket.deinit();
}
