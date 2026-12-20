const std = @import("std");
const relay = @import("relay");
const Connection = @import("Connection.zig");
const EventQueue = relay.event.EventQueue;
const TcpListener = relay.tcp.TcpListener;
const TcpListenerCallback = relay.tcp.TcpListenerCallback;
const implement = relay.polymorphism.implement.implement;

const Server = @This();

gpa: std.mem.Allocator,
// New connections are registered here, next to the listener.
queue: *EventQueue,
callback: TcpListenerCallback = implement(Server, TcpListenerCallback),

pub fn onAcceptable(self: *Server, listener: *TcpListener) void {
    const connection = self.gpa.create(Connection) catch std.process.fatal("out of memory", .{});
    connection.* = .{ .gpa = self.gpa };
    self.open(connection, listener) catch |err| {
        connection.destroy();
        switch (err) {
            // Nobody is waiting any more, for example because the client left.
            error.Again => {},
            // TODO: on Linux the client keeps waiting, so the loop spins until a connection closes (issue #2).
            error.NoFds => {},
            else => std.log.warn("cannot accept client", .{}),
        }
    };
}

fn open(self: *Server, connection: *Connection, listener: *TcpListener) !void {
    try listener.accept(&connection.socket);
    connection.socket.tcpSocket.setCallback(connection);
    try self.queue.register(&connection.socket);
    std.log.info("client connected", .{});
}
