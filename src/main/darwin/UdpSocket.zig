const sys = @import("sys.zig");
const utils = @import("utils.zig");
const DarwinEventQueue = @import("EventQueue.zig");
const Event = @import("../event/Event.zig").Event;
const EventCallback = @import("../event/Event.zig").EventCallback;
const EventQueue = @import("../event/EventQueue.zig");
const EventSource = @import("../event/EventSource.zig");
const Datagram = @import("../udp/Datagram.zig");
const UdpSocket = @import("../udp/UdpSocket.zig");
const UdpCallback = @import("../udp/UdpCallback.zig");
const SocketAddress = @import("../SocketAddress.zig");

const DarwinUdpSocket = @This();

socket: i32,
address: SocketAddress,
udpSocket: UdpSocket = .{ .vtable = &vtable },
source: EventSource = .{ .vtable = &sourceVtable, .callback = .{ .onEvent = onEvent } },
udpCallback: ?*UdpCallback = null,
queue: ?*EventQueue = null,

const vtable: UdpSocket.VTable = .{
    .setReadCallback = udpSetReadCallback,
    .send = udpSend,
    .recv = udpRecv,
    .close = udpClose,
    .deinit = udpDeinit,
};

const sourceVtable: EventSource.VTable = .{ .add = sourceAdd, .remove = sourceRemove };

pub fn init(socketAddress: SocketAddress) !DarwinUdpSocket {
    const socket = sys.socket(sys.AF.INET, sys.SOCK.DGRAM, 0);
    try check(socket);
    errdefer _ = sys.close(socket);

    const flags = sys.fcntl(socket, sys.F.GETFL);
    try check(flags);
    try check(sys.fcntl(socket, sys.F.SETFL, flags | sys.O.NONBLOCK));

    var addr = toSockaddr(socketAddress);
    var len: u32 = @sizeOf(sys.SockaddrIn);

    try check(sys.bind(socket, &addr, len));
    try check(sys.getsockname(socket, &addr, &len));

    return .{
        .socket = socket,
        .address = fromSockaddr(addr),
    };
}

// TODO: let `send` take an onWritable callback, called once when there is room again after `error.Again`.
// Constant writers can get a persistent onWritable as well.

/// Nonblocking: `error.Again` means the kernel had no room and the datagram was not sent.
/// It is not queued or retried; the caller decides whether to drop or retry.
/// UDP is lossy anyway, so dropping is usually fine, and a queue here would
/// need memory limits and write-ready events for a case that rarely happens.
pub fn send(self: *const DarwinUdpSocket, datagram: *const Datagram) !void {
    if (datagram.len > datagram.data.len) unreachable;
    const addr = toSockaddr(datagram.peer);
    try check(sys.sendto(self.socket, datagram.data.ptr, datagram.len, 0, &addr, @sizeOf(sys.SockaddrIn)));
}

/// Nonblocking: `error.Again` means no datagram is queued yet; wait until readable and retry.
/// Fills `datagram.data` and sets `len` and `peer`. `data` itself is left as is, so the
/// same Datagram can be reused. A datagram longer than `data` is silently truncated:
/// the rest is discarded, and the next `recv` returns the next datagram. `len == data.len`
/// does not tell truncation from an exact fit; that needs `recvmsg` and `MSG_TRUNC` in `msg_flags`.
pub fn recv(self: *const DarwinUdpSocket, datagram: *Datagram) !void {
    var addr: sys.SockaddrIn = undefined;
    var len: u32 = @sizeOf(sys.SockaddrIn);
    const n = sys.recvfrom(self.socket, datagram.data.ptr, datagram.data.len, 0, &addr, &len);
    try check(n);
    datagram.len = @intCast(n);
    datagram.peer = fromSockaddr(addr);
}

pub fn setReadCallback(self: *DarwinUdpSocket, callback: *UdpCallback) void {
    self.udpCallback = callback;
}

fn sourceAdd(source: *EventSource, queue: *EventQueue) EventQueue.Error!void {
    const self: *DarwinUdpSocket = @fieldParentPtr("source", source);
    self.changeRead(queue, sys.EV.ADD) catch return error.Unexpected;
    self.queue = queue;
}

fn sourceRemove(source: *EventSource, queue: *EventQueue) void {
    const self: *DarwinUdpSocket = @fieldParentPtr("source", source);
    self.changeRead(queue, sys.EV.DELETE) catch {};
    self.queue = null;
}

fn changeRead(self: *DarwinUdpSocket, queue: *EventQueue, flags: u16) !void {
    const changes = [_]sys.Kevent{.{
        .ident = @intCast(self.socket),
        .filter = sys.READ.FILTER,
        .flags = flags,
        .fflags = 0,
        .data = 0,
        .udata = &self.source.callback,
    }};
    try check(sys.kevent(DarwinEventQueue.from(queue).kq, &changes, changes.len, null, 0, null));
}

fn onEvent(callback: *EventCallback, event: *const Event) void {
    const source: *EventSource = @fieldParentPtr("callback", callback);
    const self: *DarwinUdpSocket = @fieldParentPtr("source", source);
    if (utils.toKevent(event).filter != sys.READ.FILTER) return;

    // Must be set before the socket is registered. Ignoring a missing one would make the loop spin,
    // because the kernel reports the socket again until its datagrams are read.
    const udpCallback = self.udpCallback.?;
    udpCallback.onReadable(udpCallback, &self.udpSocket);
}

fn udpSetReadCallback(udpSocket: *UdpSocket, callback: *UdpCallback) void {
    const self: *DarwinUdpSocket = @fieldParentPtr("udpSocket", udpSocket);
    self.setReadCallback(callback);
}

fn udpSend(udpSocket: *UdpSocket, datagram: *const Datagram) UdpSocket.Error!void {
    const self: *DarwinUdpSocket = @fieldParentPtr("udpSocket", udpSocket);
    self.send(datagram) catch |err| return toUdpError(err);
}

fn udpRecv(udpSocket: *UdpSocket, datagram: *Datagram) UdpSocket.Error!void {
    const self: *DarwinUdpSocket = @fieldParentPtr("udpSocket", udpSocket);
    self.recv(datagram) catch |err| return toUdpError(err);
}

fn udpClose(udpSocket: *UdpSocket) UdpSocket.Error!void {
    const self: *DarwinUdpSocket = @fieldParentPtr("udpSocket", udpSocket);
    self.close() catch |err| return toUdpError(err);
}

fn udpDeinit(udpSocket: *UdpSocket) void {
    const self: *DarwinUdpSocket = @fieldParentPtr("udpSocket", udpSocket);
    self.deinit();
}

fn toUdpError(err: anyerror) UdpSocket.Error {
    return switch (err) {
        error.Again => error.Again,
        else => error.Unexpected,
    };
}

pub fn close(self: *DarwinUdpSocket) !void {
    if (self.queue) |queue| queue.unregister(&self.source);
    try check(sys.close(self.socket));
}

pub fn deinit(self: *DarwinUdpSocket) void {
    self.close() catch {};
}

inline fn toSockaddr(address: SocketAddress) sys.SockaddrIn {
    return .{
        .port = @byteSwap(address.port),
        .addr = @byteSwap(address.addr),
    };
}

inline fn fromSockaddr(addr: sys.SockaddrIn) SocketAddress {
    return .{
        .addr = @byteSwap(addr.addr),
        .port = @byteSwap(addr.port),
    };
}

fn check(rc: anytype) !void {
    return switch (sys.errno(rc)) {
        .SUCCESS => {},
        .NOENT => error.NoEnt,
        .INTR => error.Intr,
        .BADF => error.BadF,
        .PIPE => error.Pipe,
        .AGAIN => error.Again,
        .ADDRINUSE => error.AddrInUse,
        _ => error.Unexpected,
    };
}
