const UdpSocket = @import("UdpSocket.zig").UdpSocket;

const UdpCallback = @This();

onReadable: *const fn (self: *UdpCallback, socket: *UdpSocket) void,
