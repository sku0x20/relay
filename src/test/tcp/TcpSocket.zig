const std = @import("std");
const testing = std.testing;
const platform = @import("../platform.zig").platform;
const sys = platform.sys;
const utils = @import("utils.zig");

const TcpSocket = platform.TcpSocket;
const Pair = utils.Pair;

test "read fails before accept" {
    var socket: TcpSocket = .{};

    var buf: [16]u8 = undefined;
    try testing.expectError(error.Unexpected, socket.tcpSocket.read(&buf));
}

test "read fails after close" {
    var pair = try Pair.init();
    defer _ = sys.close(pair.client);
    try pair.socket.tcpSocket.close();

    var buf: [16]u8 = undefined;
    try testing.expectError(error.Unexpected, pair.socket.tcpSocket.read(&buf));
}

test "Again when nothing arrived" {
    var pair = try Pair.init();
    defer _ = sys.close(pair.client);
    defer pair.socket.deinit();

    var buf: [16]u8 = undefined;
    try testing.expectError(error.Again, pair.socket.tcpSocket.read(&buf));
}

test "reads bytes from peer" {
    var pair = try Pair.init();
    defer _ = sys.close(pair.client);
    defer pair.socket.deinit();

    try testing.expectEqual(2, sys.send(pair.client, "hi", 2, 0));

    var buf: [16]u8 = undefined;
    const n = try readWait(&pair.socket, &buf);
    try testing.expectEqualStrings("hi", buf[0..n]);
}

test "reads 0 after peer close" {
    var pair = try Pair.init();
    defer pair.socket.deinit();
    _ = sys.close(pair.client);

    var buf: [16]u8 = undefined;
    try testing.expectEqual(0, try readWait(&pair.socket, &buf));
}

test "peer receives written bytes" {
    var pair = try Pair.init();
    defer _ = sys.close(pair.client);
    defer pair.socket.deinit();

    try testing.expectEqual(2, try pair.socket.tcpSocket.write("hi"));

    var buf: [16]u8 = undefined;
    try testing.expectEqual(2, sys.recv(pair.client, &buf, buf.len, 0));
    try testing.expectEqualStrings("hi", buf[0..2]);
}

test "write returns Closed after peer close" {
    var pair = try Pair.init();
    defer pair.socket.deinit();
    _ = sys.close(pair.client);

    try testing.expectError(error.Closed, writeUntilError(&pair.socket));
}

// Asks the kernel, because a peer that stops answering cannot be made on one machine.
test "kernel has keepalive settings" {
    var pair = try Pair.init();
    defer _ = sys.close(pair.client);
    defer pair.socket.deinit();

    try pair.socket.tcpSocket.setKeepAlive(.{ .idle = 60, .interval = 10, .count = 3 });

    const fd = pair.socket.socket;
    try testing.expect(try optionOf(fd, sys.SOL.SOCKET, sys.SO.KEEPALIVE) != 0);
    try testing.expectEqual(60, try optionOf(fd, sys.IPPROTO.TCP, platform.keepIdle));
    try testing.expectEqual(10, try optionOf(fd, sys.IPPROTO.TCP, sys.TCP.KEEPINTVL));
    try testing.expectEqual(3, try optionOf(fd, sys.IPPROTO.TCP, sys.TCP.KEEPCNT));
}

fn optionOf(fd: i32, level: c_int, name: c_int) !c_int {
    var value: c_int = undefined;
    var len: u32 = @sizeOf(c_int);
    try testing.expectEqual(0, sys.getsockopt(fd, level, name, &value, &len));
    return value;
}

fn readWait(socket: *const TcpSocket, data: []u8) !usize {
    for (0..100) |_| {
        if (socket.read(data)) |n| return n else |err| if (err != error.Again) return err;
        try testing.io.sleep(.fromMilliseconds(1), .awake);
    }
    return error.Timeout;
}

// The first write still succeeds, because the kernel only learns from the reply to it that the peer is gone.
fn writeUntilError(socket: *const TcpSocket) !void {
    for (0..100) |_| {
        _ = try socket.write("hi");
        try testing.io.sleep(.fromMilliseconds(1), .awake);
    }
}
