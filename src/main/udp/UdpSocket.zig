const Datagram = @import("Datagram.zig");
const UdpCallback = @import("UdpCallback.zig");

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

/// Call this before registering the socket with a queue, because the first event already needs the callback.
/// The socket keeps a pointer to `callback`, so it may not move until the socket is closed.
pub fn setReadCallback(self: *UdpSocket, callback: *UdpCallback) void {
    self.vtable.setReadCallback(self, callback);
}

pub fn send(self: *UdpSocket, datagram: *const Datagram) Error!void {
    return self.vtable.send(self, datagram);
}

pub fn recv(self: *UdpSocket, datagram: *Datagram) Error!void {
    return self.vtable.recv(self, datagram);
}

pub fn close(self: *UdpSocket) Error!void {
    return self.vtable.close(self);
}

pub fn deinit(self: *UdpSocket) void {
    self.vtable.deinit(self);
}
