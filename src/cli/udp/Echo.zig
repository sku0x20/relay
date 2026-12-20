const std = @import("std");
const relay = @import("relay");
const Datagram = relay.udp.Datagram;
const UdpCallback = relay.udp.UdpCallback;
const UdpSocket = relay.udp.UdpSocket;
const implement = relay.polymorphism.implement.implement;

const Echo = @This();

callback: UdpCallback = implement(Echo, UdpCallback),
// No datagram is larger than this, so none is cut off.
buf: [65535]u8 = undefined,

pub fn onReadable(self: *Echo, socket: *UdpSocket) void {
    var datagram: Datagram = .{ .data = &self.buf, .len = 0, .peer = undefined };
    socket.recv(&datagram) catch |err| return report("receive", err);
    print(&datagram);
    // `peer` is the sender, so this goes back to where it came from.
    socket.send(&datagram) catch |err| return report("send", err);
}

fn print(datagram: *const Datagram) void {
    const ip: [4]u8 = @bitCast(std.mem.nativeToBig(u32, datagram.peer.addr));
    const data = datagram.data[0..datagram.len];
    // Escaped, because a datagram can hold anything, also bytes that would mess up the terminal.
    std.log.info("{d}.{d}.{d}.{d}:{d} sent {d} bytes: {f}", .{ ip[0], ip[1], ip[2], ip[3], datagram.peer.port, data.len, std.zig.fmtString(data) });
}

fn report(action: []const u8, err: UdpSocket.Error) void {
    switch (err) {
        // No room to send, or nothing to receive after all. UDP may lose datagrams, so this one is dropped.
        error.Again => {},
        error.Unexpected => std.log.warn("cannot {s} datagram", .{action}),
    }
}
