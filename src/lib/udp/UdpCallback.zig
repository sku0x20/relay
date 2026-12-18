const UdpSocket = @import("UdpSocket.zig");
const upcast = @import("../polymorphism/upcast.zig").upcast;

const UdpCallback = @This();

vtable: *const VTable,

pub const VTable = struct {
    onReadable: *const fn (self: *UdpCallback, socket: *UdpSocket) void,
};

/// `socket` is a pointer to a `UdpSocket`, or to a struct that implements it.
pub fn onReadable(self: *UdpCallback, socket: anytype) void {
    self.vtable.onReadable(self, upcast(UdpSocket, socket));
}
