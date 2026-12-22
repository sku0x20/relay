const std = @import("std");
const relay = @import("relay");
const EchoConnection = @import("EchoConnection.zig");
const EventQueue = relay.event.EventQueue;
const TcpListener = relay.tcp.TcpListener;
const TcpListenerCallback = relay.tcp.TcpListenerCallback;
const implement = relay.polymorphism.implement.implement;

const EchoServer = @This();

gpa: std.mem.Allocator,
// New connections are registered here, next to the listener.
queue: *EventQueue,
callback: TcpListenerCallback = implement(EchoServer, TcpListenerCallback),

pub fn onAcceptable(self: *EchoServer, listener: *TcpListener) void {
    const connection = self.gpa.create(EchoConnection) catch std.process.fatal("out of memory", .{});
    connection.* = .{ .gpa = self.gpa };
    self.open(connection, listener) catch |err| {
        connection.destroy();
        switch (err) {
            // Nobody is waiting any more, for example because the client left.
            error.Again => {},
            // The listener has dropped the client.
            error.NoFds => {},
            else => std.log.warn("cannot accept client", .{}),
        }
    };
}

fn open(self: *EchoServer, connection: *EchoConnection, listener: *TcpListener) !void {
    try listener.accept(&connection.socket);
    connection.socket.tcpSocket.setCallback(connection);
    try self.queue.register(&connection.socket);
    std.log.info("client connected", .{});
}
