const TcpSocket = @import("TcpSocket.zig");
const upcast = @import("../polymorphism/upcast.zig").upcast;

const TcpCallback = @This();

vtable: *const VTable,

pub const VTable = struct {
    onReadable: *const fn (self: *TcpCallback, socket: *TcpSocket) void,
    onWritable: *const fn (self: *TcpCallback, socket: *TcpSocket) void,
};

/// `socket` is a pointer to a `TcpSocket`, or to a struct that implements it.
pub fn onReadable(self: *TcpCallback, socket: anytype) void {
    self.vtable.onReadable(self, upcast(TcpSocket, socket));
}

/// Called once when there is room again after a `write` that did not take everything.
/// The room can be too small for the rest. `write` then falls short again, and this is called again later.
/// Takes the same pointers as `onReadable`.
pub fn onWritable(self: *TcpCallback, socket: anytype) void {
    self.vtable.onWritable(self, upcast(TcpSocket, socket));
}
