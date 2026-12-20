const TcpSocket = @import("TcpSocket.zig");
const upcast = @import("../polymorphism/upcast.zig").upcast;

const TcpCallback = @This();

vtable: *const VTable,

pub const VTable = struct {
    onReadable: *const fn (self: *TcpCallback, socket: *TcpSocket) void,
};

/// `socket` is a pointer to a `TcpSocket`, or to a struct that implements it.
pub fn onReadable(self: *TcpCallback, socket: anytype) void {
    self.vtable.onReadable(self, upcast(TcpSocket, socket));
}
