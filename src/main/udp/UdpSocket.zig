const Datagram = @import("Datagram.zig");
const UdpCallback = @import("UdpCallback.zig");
const EventQueue = @import("../event/EventQueue.zig");

const UdpSocket = @This();

vtable: *const VTable,

pub const Error = error{ Again, Unexpected };

pub const VTable = struct {
    register: *const fn (self: *UdpSocket, queue: *EventQueue, callback: *UdpCallback) Error!void,
    send: *const fn (self: *UdpSocket, datagram: *const Datagram) Error!void,
    recv: *const fn (self: *UdpSocket, datagram: *Datagram) Error!void,
    close: *const fn (self: *UdpSocket) Error!void,
    deinit: *const fn (self: *UdpSocket) void,
};

/// The queue keeps pointers to the socket and `callback`, so neither may move until the socket is closed.
/// The socket keeps a pointer to the queue, so close the socket before the queue.
pub fn register(self: *UdpSocket, queue: *EventQueue, callback: *UdpCallback) Error!void {
    return self.vtable.register(self, queue, callback);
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
