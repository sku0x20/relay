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
    // `peer` is the sender, so this goes back to where it came from.
    socket.send(&datagram) catch |err| return report("send", err);
}

fn report(action: []const u8, err: UdpSocket.Error) void {
    switch (err) {
        // No room to send, or nothing to receive after all. UDP may lose datagrams, so this one is dropped.
        error.Again => {},
        error.Unexpected => std.log.warn("cannot {s} datagram", .{action}),
    }
}
