const UdpSocket = @import("UdpSocket.zig");

const UdpCallback = @This();

onReadable: *const fn (self: *UdpCallback, socket: *UdpSocket) void,
