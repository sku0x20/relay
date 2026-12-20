const TcpListener = @import("TcpListener.zig");
const upcast = @import("../polymorphism/upcast.zig").upcast;

const TcpListenerCallback = @This();

vtable: *const VTable,

pub const VTable = struct {
    onAcceptable: *const fn (self: *TcpListenerCallback, listener: *TcpListener) void,
};

/// `listener` is a pointer to a `TcpListener`, or to a struct that implements it.
pub fn onAcceptable(self: *TcpListenerCallback, listener: anytype) void {
    self.vtable.onAcceptable(self, upcast(TcpListener, listener));
}
