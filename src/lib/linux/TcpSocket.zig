const sys = @import("sys.zig");
const utils = @import("utils.zig");
const Event = @import("../event/Event.zig");
const EventQueue = @import("../event/EventQueue.zig");
const EventSource = @import("../event/EventSource.zig");
const KeepAlive = @import("../tcp/KeepAlive.zig");
const TcpCallback = @import("../tcp/TcpCallback.zig");
const TcpSocket = @import("../tcp/TcpSocket.zig");
const implement = @import("../polymorphism/implement.zig").implement;

const LinuxTcpSocket = @This();

// No connection until `accept` fills it in.
socket: i32 = -1,
tcpSocket: TcpSocket = implement(LinuxTcpSocket, TcpSocket),
source: EventSource = implement(LinuxTcpSocket, EventSource),
callback: ?*TcpCallback = null,
queue: ?*EventQueue = null,
// A `write` did not take everything, and `onWritable` has not been called for it yet.
awaitsRoom: bool = false,
paused: bool = false,

pub fn setCallback(self: *LinuxTcpSocket, callback: *TcpCallback) void {
    self.callback = callback;
}

pub fn read(self: *const LinuxTcpSocket, data: []u8) TcpSocket.Error!usize {
    const n = sys.recv(self.socket, data.ptr, data.len, 0);
    try check(n);
    return @intCast(n);
}

pub fn write(self: *LinuxTcpSocket, data: []const u8) TcpSocket.Error!usize {
    // Without NOSIGNAL, writing to a peer that is gone kills the whole process.
    const n = sys.send(self.socket, data.ptr, data.len, sys.MSG.NOSIGNAL);
    check(n) catch |err| {
        if (err == error.Again) try self.awaitRoom();
        return err;
    };
    if (n < data.len) try self.awaitRoom();
    return @intCast(n);
}

fn awaitRoom(self: *LinuxTcpSocket) EventQueue.Error!void {
    if (self.queue != null) try self.change(self.paused, true);
}

pub fn pauseRead(self: *LinuxTcpSocket) TcpSocket.Error!void {
    try self.change(true, self.awaitsRoom);
}

pub fn resumeRead(self: *LinuxTcpSocket) TcpSocket.Error!void {
    try self.change(false, self.awaitsRoom);
}

fn change(self: *LinuxTcpSocket, paused: bool, awaitsRoom: bool) EventQueue.Error!void {
    if (self.queue) |queue| {
        const old = eventsFor(self.paused, self.awaitsRoom);
        try utils.changeEvents(queue, self.socket, &self.source, old, eventsFor(paused, awaitsRoom));
    }
    self.paused = paused;
    self.awaitsRoom = awaitsRoom;
}

// OUT only while needed, because a socket is writable almost all the time and the loop would spin.
fn eventsFor(paused: bool, awaitsRoom: bool) u32 {
    const in: u32 = if (paused) 0 else sys.EPOLL.IN;
    const out: u32 = if (awaitsRoom) sys.EPOLL.OUT else 0;
    return in | out;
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

pub fn add(self: *LinuxTcpSocket, queue: *EventQueue) EventQueue.Error!void {
    try utils.changeEvents(queue, self.socket, &self.source, 0, eventsFor(self.paused, false));
    self.queue = queue;
}

pub fn remove(self: *LinuxTcpSocket, queue: *EventQueue) void {
    utils.remove(queue, self.socket);
    self.queue = null;
    self.awaitsRoom = false;
}

// epoll reports readable and writable as one event, but this calls only one of the two, because the callback may free
// the socket. If it is readable as well, the next wait reports that again.
// Everything that is not OUT counts as readable: epoll can also report an error, and then `read` is what returns it.
pub fn onEvent(self: *LinuxTcpSocket, event: *const Event) void {
    // Must be set before the socket is registered. Ignoring a missing one would make the loop spin,
    // because the kernel reports the socket again until its bytes are read.
    const callback = self.callback.?;
    if (utils.toEpollEvent(event).events & sys.EPOLL.OUT == 0) return callback.onReadable(self);

    // Before the callback, because a `write` in there can ask for it again.
    self.change(self.paused, false) catch {};
    callback.onWritable(self);
}

pub fn close(self: *LinuxTcpSocket) TcpSocket.Error!void {
    if (self.queue) |queue| queue.unregister(self);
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
