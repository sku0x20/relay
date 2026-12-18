const std = @import("std");
const testing = std.testing;
const relay = @import("relay");
const relay_exe = @import("build_options").relay_exe;
const platform = @import("../cli/platform.zig").platform;
const Datagram = relay.udp.Datagram;
const UdpSocket = platform.UdpSocket;

const loopback = 0x7f000001;

test "datagram sent back to sender" {
    var server = try std.process.spawn(testing.io, .{
        .argv = &.{ relay_exe, "0" },
        .stdout = .pipe,
        .stderr = .ignore,
    });
    defer server.kill(testing.io);

    var client = try UdpSocket.init(.{ .addr = loopback, .port = 0 });
    defer client.deinit();
    var payload = "hi".*;
    const port = try readPort(server);
    try client.send(&.{ .data = &payload, .len = payload.len, .peer = .{ .addr = loopback, .port = port } });

    var buf: [16]u8 = undefined;
    var datagram: Datagram = .{ .data = &buf, .len = 0, .peer = undefined };
    try recvWait(&client, &datagram);

    try testing.expectEqualStrings("hi", buf[0..datagram.len]);
    try testing.expectEqual(port, datagram.peer.port);
}

test "exit code 1 without port" {
    const result = try std.process.run(testing.allocator, testing.io, .{ .argv = &.{relay_exe} });
    defer testing.allocator.free(result.stdout);
    defer testing.allocator.free(result.stderr);

    try testing.expectEqual(std.process.Child.Term{ .exited = 1 }, result.term);
}

// The server prints "listening on 127.0.0.1:PORT" once it is ready.
fn readPort(server: std.process.Child) !u16 {
    var buf: [64]u8 = undefined;
    var len: usize = 0;
    while (len == 0 or buf[len - 1] != '\n') len += try server.stdout.?.readStreaming(testing.io, &.{buf[len..]});

    var port: u16 = 0;
    var place: u16 = 1;
    var i = len - 1;
    while (buf[i - 1] != ':') : (i -= 1) {
        port += (buf[i - 1] - '0') * place;
        place *|= 10;
    }
    return port;
}

fn recvWait(socket: *const UdpSocket, datagram: *Datagram) !void {
    for (0..1000) |_| {
        if (socket.recv(datagram)) |_| return else |err| if (err != error.Again) return err;
        try testing.io.sleep(.fromMilliseconds(1), .awake);
    }
    return error.Timeout;
}
