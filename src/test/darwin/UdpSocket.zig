const testing = @import("std").testing;

const UdpSocket = @import("../../main/darwin/UdpSocket.zig");
const SocketAddress = @import("../../main/SocketAddress.zig");

const localhost: SocketAddress = .{
    .addr = 0x7f000001,
    .port = 0,
};

test "bound to requested port" {
    const socket = try UdpSocket.init(.{ .addr = localhost.addr, .port = 48879 });
    defer socket.deinit();

    try testing.expectEqual(48879, socket.address.port);
}

test "Again when nothing queued" {
    const socket = try UdpSocket.init(localhost);
    defer socket.deinit();

    var buf: [16]u8 = undefined;
    var datagram: UdpSocket.Datagram = .{ .data = &buf, .len = 0, .peer = undefined };
    try testing.expectError(error.Again, socket.recv(&datagram));
}

test "payload intact after send" {
    const sender = try UdpSocket.init(localhost);
    defer sender.deinit();
    const receiver = try UdpSocket.init(localhost);
    defer receiver.deinit();

    var payload = "hi".*;
    try sender.send(&.{ .data = &payload, .len = payload.len, .peer = receiver.address });

    var buf: [16]u8 = undefined;
    var datagram: UdpSocket.Datagram = .{ .data = &buf, .len = 0, .peer = undefined };
    try recvWait(&receiver, &datagram);

    try testing.expectEqualStrings("hi", datagram.data[0..datagram.len]);
}

test "peer is sender address" {
    const sender = try UdpSocket.init(localhost);
    defer sender.deinit();
    const receiver = try UdpSocket.init(localhost);
    defer receiver.deinit();

    var payload = "hi".*;
    try sender.send(&.{ .data = &payload, .len = payload.len, .peer = receiver.address });

    var buf: [16]u8 = undefined;
    var datagram: UdpSocket.Datagram = .{ .data = &buf, .len = 0, .peer = undefined };
    try recvWait(&receiver, &datagram);

    try testing.expectEqual(sender.address, datagram.peer);
}

test "len shrinks for shorter datagram" {
    const sender = try UdpSocket.init(localhost);
    defer sender.deinit();
    const receiver = try UdpSocket.init(localhost);
    defer receiver.deinit();

    var buf: [16]u8 = undefined;
    var datagram: UdpSocket.Datagram = .{ .data = &buf, .len = 0, .peer = undefined };

    var long = "hello".*;
    try sender.send(&.{ .data = &long, .len = long.len, .peer = receiver.address });
    try recvWait(&receiver, &datagram);

    var short = "hi".*;
    try sender.send(&.{ .data = &short, .len = short.len, .peer = receiver.address });
    try recvWait(&receiver, &datagram);

    try testing.expectEqual(short.len, datagram.len);
}

fn recvWait(socket: *const UdpSocket, datagram: *UdpSocket.Datagram) !void {
    for (0..100) |_| {
        if (socket.recv(datagram)) |_| return else |err| if (err != error.Again) return err;
        try testing.io.sleep(.fromMilliseconds(1), .awake);
    }
    return error.Timeout;
}
