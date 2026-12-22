const std = @import("std");
const testing = std.testing;
const relay = @import("relay");
const relay_exe = @import("build_options").relay_exe;
const platform = @import("../cli/platform.zig").platform;
const Datagram = relay.udp.Datagram;
const UdpSocket = platform.UdpSocket;
const sys = platform.sys;

const loopback = 0x7f000001;

test "datagram sent back to sender" {
    var server = try start("udp");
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

test "bytes sent back to each client" {
    var server = try start("tcp");
    defer server.kill(testing.io);
    const port = try readPort(server);

    const first = try connect(port);
    defer _ = sys.close(first);
    const second = try connect(port);
    defer _ = sys.close(second);

    try testing.expectEqual(5, sys.send(first, "first", 5, 0));
    try testing.expectEqual(6, sys.send(second, "second", 6, 0));

    var buf: [16]u8 = undefined;
    try testing.expectEqual(5, sys.recv(first, &buf, buf.len, 0));
    try testing.expectEqualStrings("first", buf[0..5]);
    try testing.expectEqual(6, sys.recv(second, &buf, buf.len, 0));
    try testing.expectEqualStrings("second", buf[0..6]);
}

test "all bytes returned to slow client" {
    var server = try start("tcp");
    defer server.kill(testing.io);

    const client = try connect(try readPort(server));
    defer _ = sys.close(client);

    const total = try sendUntilStuck(client);
    try expectReturned(client, total);
}

test "still serving after stuck client leaves" {
    var server = try start("tcp");
    defer server.kill(testing.io);
    const port = try readPort(server);

    {
        const stuck = try connect(port);
        defer _ = sys.close(stuck);
        _ = try sendUntilStuck(stuck);
    }

    const next = try connect(port);
    defer _ = sys.close(next);
    try testing.expectEqual(2, sys.send(next, "hi", 2, sys.MSG.NOSIGNAL));

    var buf: [16]u8 = undefined;
    try testing.expectEqual(2, sys.recv(next, &buf, buf.len, 0));
    try testing.expectEqualStrings("hi", buf[0..2]);
}

test "exit code 1 without port" {
    const result = try std.process.run(testing.allocator, testing.io, .{ .argv = &.{relay_exe} });
    defer testing.allocator.free(result.stdout);
    defer testing.allocator.free(result.stderr);

    try testing.expectEqual(std.process.Child.Term{ .exited = 1 }, result.term);
}

fn start(protocol: []const u8) !std.process.Child {
    return std.process.spawn(testing.io, .{
        .argv = &.{ relay_exe, protocol, "0" },
        .stdout = .pipe,
        .stderr = .ignore,
    });
}

// `TcpSocket` cannot connect by itself yet, so this uses the system calls. The FD is blocking.
fn connect(port: u16) !i32 {
    const client = sys.socket(sys.AF.INET, sys.SOCK.STREAM, 0);
    try testing.expect(client >= 0);
    errdefer _ = sys.close(client);

    const addr: sys.SockaddrIn = .{
        .port = std.mem.nativeToBig(u16, port),
        .addr = std.mem.nativeToBig(u32, loopback),
    };
    try testing.expectEqual(0, sys.connect(client, &addr, @sizeOf(sys.SockaddrIn)));
    return client;
}

// Sends without reading, and returns how many bytes that took. A single `AGAIN` can also mean that the server is busy,
// so this waits until nothing has moved for a while. Then every buffer is full, and the server could not write either.
// Leaves `client` nonblocking, because a blocking one would be stuck in `send` for ever once the server stops reading.
fn sendUntilStuck(client: i32) !usize {
    const flags = sys.fcntl(client, sys.F.GETFL);
    try testing.expectEqual(0, sys.fcntl(client, sys.F.SETFL, flags | sys.O.NONBLOCK));

    var buf: [4096]u8 = undefined;
    var total: usize = 0;
    var idle: usize = 0;
    while (idle < 200) {
        for (&buf, total..) |*byte, i| byte.* = byteAt(i);
        // Without NOSIGNAL, a server that disconnects kills the test instead of failing it.
        const n = sys.send(client, &buf, buf.len, sys.MSG.NOSIGNAL);
        if (n == -1) {
            try testing.expectEqual(sys.E.AGAIN, sys.errno(n));
            idle += 1;
            try testing.io.sleep(.fromMilliseconds(1), .awake);
            continue;
        }
        total += @intCast(n);
        idle = 0;
    }
    return total;
}

fn expectReturned(client: i32, total: usize) !void {
    var buf: [4096]u8 = undefined;
    var received: usize = 0;
    var idle: usize = 0;
    while (received < total) {
        const n = sys.recv(client, &buf, buf.len, 0);
        if (n == -1) {
            try testing.expectEqual(sys.E.AGAIN, sys.errno(n));
            idle += 1;
            if (idle == 1000) return error.Timeout;
            try testing.io.sleep(.fromMilliseconds(1), .awake);
            continue;
        }
        if (n == 0) return error.Closed;
        const len: usize = @intCast(n);
        for (buf[0..len], received..) |byte, i| try testing.expectEqual(byteAt(i), byte);
        received += len;
        idle = 0;
    }
}

// Repeats every 251 bytes, which does not fit evenly into the server's buffer, so a lost or doubled buffer shows.
fn byteAt(i: usize) u8 {
    return @intCast(i % 251);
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
