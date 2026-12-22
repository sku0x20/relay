const std = @import("std");
const relay = @import("relay");
const platform = @import("../platform.zig").platform;
const TcpCallback = relay.tcp.TcpCallback;
const TcpSocket = relay.tcp.TcpSocket;
const implement = relay.polymorphism.implement.implement;

const EchoConnection = @This();

gpa: std.mem.Allocator,
socket: platform.TcpSocket = .{},
callback: TcpCallback = implement(EchoConnection, TcpCallback),
buf: [4096]u8 = undefined,
// The part of `buf` that is not written yet. Reading is paused until it is empty, so `buf` is not overwritten.
rest: []const u8 = &.{},

pub fn onReadable(self: *EchoConnection, socket: *TcpSocket) void {
    const len = socket.read(&self.buf) catch |err| switch (err) {
        error.Again => return,
        error.Closed, error.Unexpected => return self.end("connection lost"),
    };
    if (len == 0) return self.end("client closed");

    const data = self.buf[0..len];
    // Escaped, because the bytes can be anything, also some that would mess up the terminal.
    std.log.info("received {d} bytes: {f}", .{ len, std.zig.fmtString(data) });

    self.rest = data;
    self.writeRest(socket) catch self.end("connection lost");
}

pub fn onWritable(self: *EchoConnection, socket: *TcpSocket) void {
    self.writeRest(socket) catch self.end("connection lost");
}

fn writeRest(self: *EchoConnection, socket: *TcpSocket) TcpSocket.Error!void {
    const written = socket.write(self.rest) catch |err| if (err == error.Again) 0 else return err;
    self.rest = self.rest[written..];
    if (self.rest.len > 0) try socket.pauseRead() else try socket.resumeRead();
}

fn end(self: *EchoConnection, reason: []const u8) void {
    std.log.info("{s}", .{reason});
    self.destroy();
}

pub fn destroy(self: *EchoConnection) void {
    self.socket.deinit();
    self.gpa.destroy(self);
}
