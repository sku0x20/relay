const Datagram = @import("Datagram.zig");
const UdpCallback = @import("UdpCallback.zig");
const upcast = @import("../polymorphism/upcast.zig").upcast;

const UdpSocket = @This();

vtable: *const VTable,

pub const Error = error{ Again, Unexpected };

pub const VTable = struct {
    setReadCallback: *const fn (self: *UdpSocket, callback: *UdpCallback) void,
    send: *const fn (self: *UdpSocket, datagram: *const Datagram) Error!void,
    recv: *const fn (self: *UdpSocket, datagram: *Datagram) Error!void,
    close: *const fn (self: *UdpSocket) Error!void,
    deinit: *const fn (self: *UdpSocket) void,
};

/// `callback` is a pointer to a `UdpCallback`, or to a struct that implements it.
/// Call this before registering the socket with a queue, because the first event already needs the callback.
/// The socket keeps a pointer to it, so it may not move until the socket is closed.
pub fn setReadCallback(self: *UdpSocket, callback: anytype) void {
    self.vtable.setReadCallback(self, upcast(UdpCallback, callback));
}

// TODO: let `send` take an onWritable callback, called once when there is room again after `error.Again`.
// Constant writers can get a persistent onWritable as well.

/// Nonblocking: `error.Again` means the kernel had no room and the datagram was not sent.
/// It is not queued or retried; the caller decides whether to drop or retry.
/// UDP is lossy anyway, so dropping is usually fine, and a queue here would
/// need memory limits and write-ready events for a case that rarely happens.
pub fn send(self: *UdpSocket, datagram: *const Datagram) Error!void {
    return self.vtable.send(self, datagram);
}

/// Nonblocking: `error.Again` means no datagram is queued yet; wait until readable and retry.
/// Fills `datagram.data` and sets `len` and `peer`. `data` itself is left as is, so the
/// same Datagram can be reused. A datagram longer than `data` is silently truncated:
/// the rest is discarded, and the next `recv` returns the next datagram. `len == data.len`
/// does not tell truncation from an exact fit; that needs `recvmsg` and `MSG_TRUNC` in `msg_flags`.
pub fn recv(self: *UdpSocket, datagram: *Datagram) Error!void {
    return self.vtable.recv(self, datagram);
}

pub fn close(self: *UdpSocket) Error!void {
    return self.vtable.close(self);
}

pub fn deinit(self: *UdpSocket) void {
    self.vtable.deinit(self);
}
