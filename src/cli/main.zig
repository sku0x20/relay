const std = @import("std");
const relay = @import("relay");
const platform = @import("platform.zig").platform;
const Echo = @import("Echo.zig");
const EventLoop = relay.event.EventLoop;
const EventQueue = platform.EventQueue;
const UdpSocket = platform.UdpSocket;

const loopback = 0x7f000001;

pub fn run(init: std.process.Init) !void {
    const args = try init.minimal.args.toSlice(init.arena.allocator());
    if (args.len != 2) std.process.fatal("usage: relay <port>", .{});
    const port = std.fmt.parseInt(u16, args[1], 10) catch std.process.fatal("not a port: {s}", .{args[1]});

    var queue = try EventQueue.init();
    defer queue.close() catch {};
    var loop = EventLoop.init(&queue);

    var socket = UdpSocket.init(.{ .addr = loopback, .port = port }) catch |err| switch (err) {
        error.AddrInUse => std.process.fatal("port {d} is already in use", .{port}),
        else => return err,
    };
    defer socket.deinit();

    var echo: Echo = .{};
    socket.udpSocket.setReadCallback(&echo);
    try queue.eventQueue.register(&socket);

    // Port 0 lets the system pick one, so this is the only way to learn which.
    var buf: [64]u8 = undefined;
    const line = try std.fmt.bufPrint(&buf, "listening on 127.0.0.1:{d}\n", .{socket.address.port});
    try std.Io.File.stdout().writeStreamingAll(init.io, line);

    try loop.run();
}
