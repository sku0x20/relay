const sys = @import("sys.zig");
const utils = @import("utils.zig");
const Event = @import("../event/Event.zig");
const EventQueue = @import("../event/EventQueue.zig");
const EventSource = @import("../event/EventSource.zig");
const KeepAlive = @import("../tcp/KeepAlive.zig");
const TcpCallback = @import("../tcp/TcpCallback.zig");
const TcpSocket = @import("../tcp/TcpSocket.zig");
const implement = @import("../polymorphism/implement.zig").implement;

const DarwinTcpSocket = @This();

// No connection until `accept` fills it in.
socket: i32 = -1,
tcpSocket: TcpSocket = implement(DarwinTcpSocket, TcpSocket),
source: EventSource = implement(DarwinTcpSocket, EventSource),
callback: ?*TcpCallback = null,
queue: ?*EventQueue = null,
paused: bool = false,

pub fn setCallback(self: *DarwinTcpSocket, callback: *TcpCallback) void {
    self.callback = callback;
}

pub fn read(self: *const DarwinTcpSocket, data: []u8) TcpSocket.Error!usize {
    const n = sys.recv(self.socket, data.ptr, data.len, 0);
    try check(n);
    return @intCast(n);
}

pub fn write(self: *DarwinTcpSocket, data: []const u8) TcpSocket.Error!usize {
    // Without NOSIGNAL, writing to a peer that is gone kills the whole process.
    const n = sys.send(self.socket, data.ptr, data.len, sys.MSG.NOSIGNAL);
    check(n) catch |err| {
        if (err == error.Again) try self.awaitRoom();
        return err;
    };
    if (n < data.len) try self.awaitRoom();
    return @intCast(n);
}

// Only once, because a socket is writable almost all the time and the loop would spin.
fn awaitRoom(self: *DarwinTcpSocket) TcpSocket.Error!void {
    const queue = self.queue orelse return;
    utils.changeWrite(queue, self.socket, &self.source, sys.EV.ADD | sys.EV.ONESHOT) catch return error.Unexpected;
}

pub fn pauseRead(self: *DarwinTcpSocket) TcpSocket.Error!void {
    try self.setPaused(true);
}

pub fn resumeRead(self: *DarwinTcpSocket) TcpSocket.Error!void {
    try self.setPaused(false);
}

fn setPaused(self: *DarwinTcpSocket, paused: bool) TcpSocket.Error!void {
    if (self.paused == paused) return;
    const flags = if (paused) sys.EV.DISABLE else sys.EV.ENABLE;
    if (self.queue) |queue| utils.changeRead(queue, self.socket, &self.source, flags) catch return error.Unexpected;
    self.paused = paused;
}

pub fn setKeepAlive(self: *const DarwinTcpSocket, keepAlive: KeepAlive) TcpSocket.Error!void {
    try self.setOption(sys.IPPROTO.TCP, sys.TCP.KEEPALIVE, keepAlive.idle);
    try self.setOption(sys.IPPROTO.TCP, sys.TCP.KEEPINTVL, keepAlive.interval);
    try self.setOption(sys.IPPROTO.TCP, sys.TCP.KEEPCNT, keepAlive.count);
    try self.setOption(sys.SOL.SOCKET, sys.SO.KEEPALIVE, 1);
}

fn setOption(self: *const DarwinTcpSocket, level: c_int, name: c_int, value: c_int) TcpSocket.Error!void {
    try check(sys.setsockopt(self.socket, level, name, &value, @sizeOf(c_int)));
}

pub fn add(self: *DarwinTcpSocket, queue: *EventQueue) EventQueue.Error!void {
    const flags = if (self.paused) sys.EV.ADD | sys.EV.DISABLE else sys.EV.ADD;
    utils.changeRead(queue, self.socket, &self.source, flags) catch return error.Unexpected;
    self.queue = queue;
}

pub fn remove(self: *DarwinTcpSocket, queue: *EventQueue) void {
    utils.changeRead(queue, self.socket, &self.source, sys.EV.DELETE) catch {};
    // Fails when no write is waiting for room, which is fine.
    utils.changeWrite(queue, self.socket, &self.source, sys.EV.DELETE) catch {};
    self.queue = null;
}

pub fn onEvent(self: *DarwinTcpSocket, event: *const Event) void {
    // Must be set before the socket is registered. Ignoring a missing one would make the loop spin,
    // because the kernel reports the socket again until its bytes are read.
    const callback = self.callback.?;
    if (utils.toKevent(event).filter == sys.WRITE.FILTER) return callback.onWritable(self);
    // The read event can be in the same batch as the write event whose callback paused reading.
    if (!self.paused) callback.onReadable(self);
}

pub fn close(self: *DarwinTcpSocket) TcpSocket.Error!void {
    if (self.queue) |queue| queue.unregister(self);
    try check(sys.close(self.socket));
}

pub fn deinit(self: *DarwinTcpSocket) void {
    self.close() catch {};
}

fn check(rc: anytype) TcpSocket.Error!void {
    utils.check(rc) catch |err| return switch (err) {
        error.Again => error.Again,
        error.Pipe, error.ConnReset, error.TimedOut => error.Closed,
        else => error.Unexpected,
    };
}
