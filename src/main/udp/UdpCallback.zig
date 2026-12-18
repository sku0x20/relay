const UdpSocket = @import("UdpSocket.zig");

const UdpCallback = @This();

vtable: *const VTable,

pub const VTable = struct {
    onReadable: *const fn (self: *UdpCallback, socket: *UdpSocket) void,
};

pub fn onReadable(self: *UdpCallback, socket: *UdpSocket) void {
    self.vtable.onReadable(self, socket);
}
