const Datagram = @import("Datagram.zig");

const Udp = @This();

vtable: *const VTable,

pub const Error = error{ Again, Unexpected };

pub const VTable = struct {
    send: *const fn (self: *Udp, datagram: *const Datagram) Error!void,
    recv: *const fn (self: *Udp, datagram: *Datagram) Error!void,
};

pub fn send(self: *Udp, datagram: *const Datagram) Error!void {
    return self.vtable.send(self, datagram);
}

pub fn recv(self: *Udp, datagram: *Datagram) Error!void {
    return self.vtable.recv(self, datagram);
}
