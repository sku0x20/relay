const Udp = @import("Udp.zig");

const UdpCallback = @This();

onReadable: *const fn (self: *UdpCallback, udp: *Udp) void,
