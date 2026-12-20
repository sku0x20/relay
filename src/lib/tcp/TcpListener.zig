const TcpListenerCallback = @import("TcpListenerCallback.zig");
const TcpSocket = @import("TcpSocket.zig");
const upcast = @import("../polymorphism/upcast.zig").upcast;

const TcpListener = @This();

vtable: *const VTable,

pub const Error = error{ Again, NoFds, Unexpected };

pub const VTable = struct {
    setCallback: *const fn (self: *TcpListener, callback: *TcpListenerCallback) void,
    accept: *const fn (self: *TcpListener, socket: *TcpSocket) Error!void,
    close: *const fn (self: *TcpListener) Error!void,
    deinit: *const fn (self: *TcpListener) void,
};

/// `callback` is a pointer to a `TcpListenerCallback`, or to a struct that implements it.
/// Call this before registering the listener with a queue, because the first event already needs the callback.
/// The listener keeps a pointer to it, so it may not move until the listener is closed.
pub fn setCallback(self: *TcpListener, callback: anytype) void {
    self.vtable.setCallback(self, upcast(TcpListenerCallback, callback));
}

/// Puts the next waiting connection into `socket`, which is a pointer to a `TcpSocket`, or to a struct that implements it.
/// It must not hold an open connection already, because that one would be overwritten and never closed.
/// On an error, `socket` is left as is.
/// Nonblocking: `error.Again` means nobody is waiting.
/// `error.NoFds` means the process or the system has too many files open. macOS drops the client then, but Linux
/// keeps it waiting, so the loop reports the listener again at once, until an FD is free.
pub fn accept(self: *TcpListener, socket: anytype) Error!void {
    return self.vtable.accept(self, upcast(TcpSocket, socket));
}

pub fn close(self: *TcpListener) Error!void {
    return self.vtable.close(self);
}

pub fn deinit(self: *TcpListener) void {
    self.vtable.deinit(self);
}
