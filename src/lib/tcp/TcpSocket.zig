const KeepAlive = @import("KeepAlive.zig");
const TcpCallback = @import("TcpCallback.zig");
const upcast = @import("../polymorphism/upcast.zig").upcast;

const TcpSocket = @This();

vtable: *const VTable,

/// `Closed` means the peer is gone. It has its own name because that is normal for TCP, not a fault.
pub const Error = error{ Again, Closed, Unexpected };

pub const VTable = struct {
    setCallback: *const fn (self: *TcpSocket, callback: *TcpCallback) void,
    read: *const fn (self: *TcpSocket, data: []u8) Error!usize,
    write: *const fn (self: *TcpSocket, data: []const u8) Error!usize,
    setKeepAlive: *const fn (self: *TcpSocket, keepAlive: KeepAlive) Error!void,
    close: *const fn (self: *TcpSocket) Error!void,
    deinit: *const fn (self: *TcpSocket) void,
};

/// `callback` is a pointer to a `TcpCallback`, or to a struct that implements it.
/// Call this before registering the socket with a queue, because the first event already needs the callback.
/// The socket keeps a pointer to it, so it may not move until the socket is closed.
pub fn setCallback(self: *TcpSocket, callback: anytype) void {
    self.vtable.setCallback(self, upcast(TcpCallback, callback));
}

/// Returns how many bytes of `data` were filled. 0 means the peer has finished sending,
/// so `data` may not be empty, or the two cannot be told apart.
/// Nonblocking: `error.Again` means nothing has arrived yet.
pub fn read(self: *TcpSocket, data: []u8) Error!usize {
    return self.vtable.read(self, data);
}

/// Returns how many bytes were taken, which can be fewer than `data` has. The caller keeps the rest and retries.
/// Nonblocking: `error.Again` means there was no room for any of it.
/// In both cases `onWritable` is called once when there is room again. For that, the socket must be registered with
/// a queue when this is called, and unregistering it cancels the call.
pub fn write(self: *TcpSocket, data: []const u8) Error!usize {
    return self.vtable.write(self, data);
}

/// Lets the kernel check that a quiet peer is still there. Without this, a peer that disappears without closing,
/// for example because it lost power, is never noticed while nothing is written to it.
/// When the peer does not answer, the socket becomes readable and `read` returns `error.Closed`.
pub fn setKeepAlive(self: *TcpSocket, keepAlive: KeepAlive) Error!void {
    return self.vtable.setKeepAlive(self, keepAlive);
}

pub fn close(self: *TcpSocket) Error!void {
    return self.vtable.close(self);
}

pub fn deinit(self: *TcpSocket) void {
    self.vtable.deinit(self);
}
