const TcpListenerCallback = @import("TcpListenerCallback.zig");
const upcast = @import("../polymorphism/upcast.zig").upcast;

const TcpListener = @This();

vtable: *const VTable,

pub const Error = error{Unexpected};

// There is no `accept` here, because it returns the platform's own socket type.
pub const VTable = struct {
    setCallback: *const fn (self: *TcpListener, callback: *TcpListenerCallback) void,
    close: *const fn (self: *TcpListener) Error!void,
    deinit: *const fn (self: *TcpListener) void,
};

/// `callback` is a pointer to a `TcpListenerCallback`, or to a struct that implements it.
/// Call this before registering the listener with a queue, because the first event already needs the callback.
/// The listener keeps a pointer to it, so it may not move until the listener is closed.
pub fn setCallback(self: *TcpListener, callback: anytype) void {
    self.vtable.setCallback(self, upcast(TcpListenerCallback, callback));
}

pub fn close(self: *TcpListener) Error!void {
    return self.vtable.close(self);
}

pub fn deinit(self: *TcpListener) void {
    self.vtable.deinit(self);
}
