const sys = @import("sys.zig");
const utils = @import("utils.zig");
const KeepAlive = @import("../tcp/KeepAlive.zig");
const TcpCallback = @import("../tcp/TcpCallback.zig");
const TcpSocket = @import("../tcp/TcpSocket.zig");
const implement = @import("../polymorphism/implement.zig").implement;

const LinuxTcpSocket = @This();

// No connection until `accept` fills it in.
socket: i32 = -1,
tcpSocket: TcpSocket = implement(LinuxTcpSocket, TcpSocket),
callback: ?*TcpCallback = null,

pub fn setCallback(self: *LinuxTcpSocket, callback: *TcpCallback) void {
    self.callback = callback;
}

pub fn read(self: *const LinuxTcpSocket, data: []u8) TcpSocket.Error!usize {
    const n = sys.recv(self.socket, data.ptr, data.len, 0);
    try check(n);
    return @intCast(n);
}

pub fn write(self: *const LinuxTcpSocket, data: []const u8) TcpSocket.Error!usize {
    // Without NOSIGNAL, writing to a peer that is gone kills the whole process.
    const n = sys.send(self.socket, data.ptr, data.len, sys.MSG.NOSIGNAL);
    try check(n);
    return @intCast(n);
}

pub fn setKeepAlive(self: *const LinuxTcpSocket, keepAlive: KeepAlive) TcpSocket.Error!void {
    try self.setOption(sys.IPPROTO.TCP, sys.TCP.KEEPIDLE, keepAlive.idle);
    try self.setOption(sys.IPPROTO.TCP, sys.TCP.KEEPINTVL, keepAlive.interval);
    try self.setOption(sys.IPPROTO.TCP, sys.TCP.KEEPCNT, keepAlive.count);
    try self.setOption(sys.SOL.SOCKET, sys.SO.KEEPALIVE, 1);
}

fn setOption(self: *const LinuxTcpSocket, level: c_int, name: c_int, value: c_int) TcpSocket.Error!void {
    try check(sys.setsockopt(self.socket, level, name, &value, @sizeOf(c_int)));
}

pub fn close(self: *LinuxTcpSocket) TcpSocket.Error!void {
    try check(sys.close(self.socket));
}

pub fn deinit(self: *LinuxTcpSocket) void {
    self.close() catch {};
}

fn check(rc: anytype) TcpSocket.Error!void {
    utils.check(rc) catch |err| return switch (err) {
        error.Again => error.Again,
        error.Pipe, error.ConnReset, error.TimedOut => error.Closed,
        else => error.Unexpected,
    };
}
