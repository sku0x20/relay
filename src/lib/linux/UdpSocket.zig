const sys = @import("sys.zig");
const utils = @import("utils.zig");
const Event = @import("../event/Event.zig");
const EventQueue = @import("../event/EventQueue.zig");
const EventSource = @import("../event/EventSource.zig");
const Datagram = @import("../udp/Datagram.zig");
const UdpSocket = @import("../udp/UdpSocket.zig");
const UdpCallback = @import("../udp/UdpCallback.zig");
const implement = @import("../polymorphism/implement.zig").implement;
const SocketAddress = @import("../SocketAddress.zig");
const check = utils.check;
const fromSockaddr = utils.fromSockaddr;
const toSockaddr = utils.toSockaddr;

const LinuxUdpSocket = @This();

socket: i32,
address: SocketAddress,
udpSocket: UdpSocket = implement(LinuxUdpSocket, UdpSocket),
source: EventSource = implement(LinuxUdpSocket, EventSource),
udpCallback: ?*UdpCallback = null,
queue: ?*EventQueue = null,

pub fn init(socketAddress: SocketAddress) !LinuxUdpSocket {
    // Linux can open a socket as nonblocking in one call. macOS needs fcntl for it.
    const socket = sys.socket(sys.AF.INET, sys.SOCK.DGRAM | sys.SOCK.NONBLOCK, 0);
    try check(socket);
    errdefer _ = sys.close(socket);

    var addr = toSockaddr(socketAddress);
    var len: u32 = @sizeOf(sys.SockaddrIn);

    try check(sys.bind(socket, &addr, len));
    try check(sys.getsockname(socket, &addr, &len));

    return .{
        .socket = socket,
        .address = fromSockaddr(addr),
    };
}

pub fn send(self: *const LinuxUdpSocket, datagram: *const Datagram) UdpSocket.Error!void {
    if (datagram.len > datagram.data.len) unreachable;
    const addr = toSockaddr(datagram.peer);
    try udpCheck(sys.sendto(self.socket, datagram.data.ptr, datagram.len, 0, &addr, @sizeOf(sys.SockaddrIn)));
}

pub fn recv(self: *const LinuxUdpSocket, datagram: *Datagram) UdpSocket.Error!void {
    var addr: sys.SockaddrIn = undefined;
    var len: u32 = @sizeOf(sys.SockaddrIn);
    const n = sys.recvfrom(self.socket, datagram.data.ptr, datagram.data.len, 0, &addr, &len);
    try udpCheck(n);
    datagram.len = @intCast(n);
    datagram.peer = fromSockaddr(addr);
}

pub fn setReadCallback(self: *LinuxUdpSocket, callback: *UdpCallback) void {
    self.udpCallback = callback;
}

pub fn add(self: *LinuxUdpSocket, queue: *EventQueue) EventQueue.Error!void {
    try utils.addRead(queue, self.socket, &self.source);
    self.queue = queue;
}

pub fn remove(self: *LinuxUdpSocket, queue: *EventQueue) void {
    utils.remove(queue, self.socket);
    self.queue = null;
}

// Does not look at what the event says. Only IN is asked for, but epoll can report an error as well,
// and then `recv` is what returns it.
pub fn onEvent(self: *LinuxUdpSocket, _: *const Event) void {
    // Must be set before the socket is registered. Ignoring a missing one would make the loop spin,
    // because the kernel reports the socket again until its datagrams are read.
    self.udpCallback.?.onReadable(self);
}

pub fn close(self: *LinuxUdpSocket) UdpSocket.Error!void {
    if (self.queue) |queue| queue.unregister(self);
    try udpCheck(sys.close(self.socket));
}

pub fn deinit(self: *LinuxUdpSocket) void {
    self.close() catch {};
}

fn udpCheck(rc: anytype) UdpSocket.Error!void {
    check(rc) catch |err| return switch (err) {
        error.Again => error.Again,
        // The network interface's queue is full. The socket is fine, so it must not look broken.
        error.NoBufs => error.Again,
        else => error.Unexpected,
    };
}
