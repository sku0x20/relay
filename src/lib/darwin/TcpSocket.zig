const sys = @import("sys.zig");
const utils = @import("utils.zig");
const TcpCallback = @import("../tcp/TcpCallback.zig");
const TcpSocket = @import("../tcp/TcpSocket.zig");
const implement = @import("../polymorphism/implement.zig").implement;

const DarwinTcpSocket = @This();

// No connection until `accept` fills it in.
socket: i32 = -1,
tcpSocket: TcpSocket = implement(DarwinTcpSocket, TcpSocket),
tcpCallback: ?*TcpCallback = null,

pub fn setCallback(self: *DarwinTcpSocket, callback: *TcpCallback) void {
    self.tcpCallback = callback;
}

pub fn read(self: *const DarwinTcpSocket, data: []u8) TcpSocket.Error!usize {
    const n = sys.recv(self.socket, data.ptr, data.len, 0);
    try check(n);
    return @intCast(n);
}

pub fn write(self: *const DarwinTcpSocket, data: []const u8) TcpSocket.Error!usize {
    // Without NOSIGNAL, writing to a peer that is gone kills the whole process.
    const n = sys.send(self.socket, data.ptr, data.len, sys.MSG.NOSIGNAL);
    try check(n);
    return @intCast(n);
}

pub fn close(self: *DarwinTcpSocket) TcpSocket.Error!void {
    try check(sys.close(self.socket));
}

pub fn deinit(self: *DarwinTcpSocket) void {
    self.close() catch {};
}

fn check(rc: anytype) TcpSocket.Error!void {
    utils.check(rc) catch |err| return switch (err) {
        error.Again => error.Again,
        error.Pipe, error.ConnReset => error.Closed,
        else => error.Unexpected,
    };
}
