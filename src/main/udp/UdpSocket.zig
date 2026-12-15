const Datagram = @import("Datagram.zig");

const UdpSocket = @This();

vtable: *const VTable,

pub const Error = error{ Again, Unexpected };

pub const VTable = struct {
    send: *const fn (self: *UdpSocket, datagram: *const Datagram) Error!void,
    recv: *const fn (self: *UdpSocket, datagram: *Datagram) Error!void,
};

pub fn send(self: *UdpSocket, datagram: *const Datagram) Error!void {
    return self.vtable.send(self, datagram);
}

pub fn recv(self: *UdpSocket, datagram: *Datagram) Error!void {
    return self.vtable.recv(self, datagram);
}
