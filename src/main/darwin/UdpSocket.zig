const sys = @import("sys.zig");
const utils = @import("utils.zig");
const DarwinEventQueue = @import("EventQueue.zig");
const Event = @import("../event/Event.zig").Event;
const EventQueue = @import("../event/EventQueue.zig");
const EventSource = @import("../event/EventSource.zig");
const Datagram = @import("../udp/Datagram.zig");
const UdpSocket = @import("../udp/UdpSocket.zig");
const UdpCallback = @import("../udp/UdpCallback.zig");
const downcast = @import("../polymorphism/downcast.zig").downcast;
const implement = @import("../polymorphism/implement.zig").implement;
const SocketAddress = @import("../SocketAddress.zig");

const DarwinUdpSocket = @This();

socket: i32,
address: SocketAddress,
udpSocket: UdpSocket = implement(DarwinUdpSocket, UdpSocket),
source: EventSource = implement(DarwinUdpSocket, EventSource),
udpCallback: ?*UdpCallback = null,
queue: ?*EventQueue = null,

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
/// To retry, wait a little first: macOS reports a UDP socket as writable all the time,
/// so waiting for that would retry at once, again and again.
pub fn send(self: *const DarwinUdpSocket, datagram: *const Datagram) UdpSocket.Error!void {
    if (datagram.len > datagram.data.len) unreachable;
    const addr = toSockaddr(datagram.peer);
    try udpCheck(sys.sendto(self.socket, datagram.data.ptr, datagram.len, 0, &addr, @sizeOf(sys.SockaddrIn)));
}

/// Nonblocking: `error.Again` means no datagram is queued yet; wait until readable and retry.
/// Fills `datagram.data` and sets `len` and `peer`. `data` itself is left as is, so the
/// same Datagram can be reused. A datagram longer than `data` is silently truncated:
/// the rest is discarded, and the next `recv` returns the next datagram. `len == data.len`
/// does not tell truncation from an exact fit; that needs `recvmsg` and `MSG_TRUNC` in `msg_flags`.
pub fn recv(self: *const DarwinUdpSocket, datagram: *Datagram) UdpSocket.Error!void {
    var addr: sys.SockaddrIn = undefined;
    var len: u32 = @sizeOf(sys.SockaddrIn);
    const n = sys.recvfrom(self.socket, datagram.data.ptr, datagram.data.len, 0, &addr, &len);
    try udpCheck(n);
    datagram.len = @intCast(n);
    datagram.peer = fromSockaddr(addr);
}

pub fn setReadCallback(self: *DarwinUdpSocket, callback: *UdpCallback) void {
    self.udpCallback = callback;
}

pub fn add(self: *DarwinUdpSocket, queue: *EventQueue) EventQueue.Error!void {
    self.changeRead(queue, sys.EV.ADD) catch return error.Unexpected;
    self.queue = queue;
}

pub fn remove(self: *DarwinUdpSocket, queue: *EventQueue) void {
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
        .udata = &self.source,
    }};
    // Safe, because macOS sockets are only ever used with a macOS queue.
    const kq = downcast(DarwinEventQueue, queue).kq;
    try check(sys.kevent(kq, &changes, changes.len, null, 0, null));
}

pub fn onEvent(self: *DarwinUdpSocket, event: *const Event) void {
    if (utils.toKevent(event).filter != sys.READ.FILTER) return;

    // Must be set before the socket is registered. Ignoring a missing one would make the loop spin,
    // because the kernel reports the socket again until its datagrams are read.
    self.udpCallback.?.onReadable(self);
}

fn udpCheck(rc: anytype) UdpSocket.Error!void {
    check(rc) catch |err| return switch (err) {
        error.Again => error.Again,
        // The network interface's queue is full. The socket is fine, so it must not look broken.
        error.NoBufs => error.Again,
        else => error.Unexpected,
    };
}

pub fn close(self: *DarwinUdpSocket) UdpSocket.Error!void {
    if (self.queue) |queue| queue.unregister(self);
    try udpCheck(sys.close(self.socket));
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
        .NOBUFS => error.NoBufs,
        _ => error.Unexpected,
    };
}
