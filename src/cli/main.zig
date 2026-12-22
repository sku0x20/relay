const std = @import("std");
const relay = @import("relay");
const platform = @import("platform.zig").platform;
const Echo = @import("udp/Echo.zig");
const EchoServer = @import("tcp/EchoServer.zig");
const EventLoop = relay.event.EventLoop;
const EventQueue = platform.EventQueue;
const SocketAddress = relay.SocketAddress;
const TcpListener = platform.TcpListener;
const UdpSocket = platform.UdpSocket;

const loopback = 0x7f000001;
const usage = "usage: relay <tcp|udp> <port>";

pub fn run(init: std.process.Init) !void {
    const args = try init.minimal.args.toSlice(init.arena.allocator());
    if (args.len != 3) std.process.fatal(usage, .{});
    const protocol = std.meta.stringToEnum(enum { tcp, udp }, args[1]) orelse std.process.fatal(usage, .{});
    const port = std.fmt.parseInt(u16, args[2], 10) catch std.process.fatal("not a port: {s}", .{args[2]});

    var queue = try EventQueue.init();
    defer queue.close() catch {};
    switch (protocol) {
        .tcp => try runTcp(init, &queue, port),
        .udp => try runUdp(init, &queue, port),
    }
}

fn runTcp(init: std.process.Init, queue: *EventQueue, port: u16) !void {
    var listener = TcpListener.init(.{ .addr = loopback, .port = port }) catch |err| return bindFailed(err, port);
    defer listener.deinit();

    var server: EchoServer = .{ .gpa = init.gpa, .queue = &queue.eventQueue };
    listener.tcpListener.setCallback(&server);
    try queue.eventQueue.register(&listener);

    try printAddress(init.io, listener.address);
    var loop = EventLoop.init(queue);
    try loop.run();
}

fn runUdp(init: std.process.Init, queue: *EventQueue, port: u16) !void {
    var socket = UdpSocket.init(.{ .addr = loopback, .port = port }) catch |err| return bindFailed(err, port);
    defer socket.deinit();

    var echo: Echo = .{};
    socket.udpSocket.setReadCallback(&echo);
    try queue.eventQueue.register(&socket);

    try printAddress(init.io, socket.address);
    var loop = EventLoop.init(queue);
    try loop.run();
}

fn bindFailed(err: anyerror, port: u16) anyerror {
    if (err == error.AddrInUse) std.process.fatal("port {d} is already in use", .{port});
    return err;
}

// Port 0 lets the system pick one, so this is the only way to learn which.
fn printAddress(io: std.Io, address: SocketAddress) !void {
    var buf: [64]u8 = undefined;
    const line = try std.fmt.bufPrint(&buf, "listening on 127.0.0.1:{d}\n", .{address.port});
    try std.Io.File.stdout().writeStreamingAll(io, line);
}
