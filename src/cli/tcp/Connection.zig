const std = @import("std");
const relay = @import("relay");
const platform = @import("../platform.zig").platform;
const TcpCallback = relay.tcp.TcpCallback;
const TcpSocket = relay.tcp.TcpSocket;
const implement = relay.polymorphism.implement.implement;

const Connection = @This();

gpa: std.mem.Allocator,
socket: platform.TcpSocket = .{},
callback: TcpCallback = implement(Connection, TcpCallback),
buf: [4096]u8 = undefined,

pub fn onReadable(self: *Connection, socket: *TcpSocket) void {
    const len = socket.read(&self.buf) catch |err| switch (err) {
        error.Again => return,
        error.Closed, error.Unexpected => return self.end("connection lost"),
    };
    if (len == 0) return self.end("client closed");

    const data = self.buf[0..len];
    // Escaped, because the bytes can be anything, also some that would mess up the terminal.
    std.log.info("received {d} bytes: {f}", .{ len, std.zig.fmtString(data) });

    const written = socket.write(data) catch |err| switch (err) {
        error.Again => 0,
        error.Closed, error.Unexpected => return self.end("connection lost"),
    };
    // TODO: keep the rest for `onWritable`, once reading can be paused until then.
    if (written < len) self.end("client reads too slowly");
}

// Never called, because the connection ends when a write falls short.
pub fn onWritable(_: *Connection, _: *TcpSocket) void {}

fn end(self: *Connection, reason: []const u8) void {
    std.log.info("{s}", .{reason});
    self.destroy();
}

pub fn destroy(self: *Connection) void {
    self.socket.deinit();
    self.gpa.destroy(self);
}
