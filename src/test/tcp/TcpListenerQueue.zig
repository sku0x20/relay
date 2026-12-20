const testing = @import("std").testing;
const platform = @import("../platform.zig").platform;
const sys = platform.sys;
const utils = @import("utils.zig");

const Event = @import("../../lib/event/Event.zig");
const EventLoop = @import("../../lib/event/EventLoop.zig");
const TcpListener = @import("../../lib/tcp/TcpListener.zig");
const TcpListenerCallback = @import("../../lib/tcp/TcpListenerCallback.zig");
const implement = @import("../../lib/polymorphism/implement.zig").implement;

const Server = struct {
    callback: TcpListenerCallback = implement(Server, TcpListenerCallback),
    socket: platform.TcpSocket = .{},
    accepted: usize = 0,

    pub fn onAcceptable(self: *Server, listener: *TcpListener) void {
        listener.accept(&self.socket) catch return;
        self.accepted += 1;
    }
};

test "client accepted in onAcceptable" {
    var queue = try platform.EventQueue.init();
    defer queue.close() catch {};
    var loop = EventLoop.init(&queue);

    var listener = try platform.TcpListener.init(utils.localhost);
    defer listener.deinit();

    var server: Server = .{};
    defer server.socket.deinit();
    listener.tcpListener.setCallback(&server);
    try queue.eventQueue.register(&listener);

    const client = try utils.connect(listener.address);
    defer _ = sys.close(client);

    try loop.runOnce(1000);

    try testing.expectEqual(1, server.accepted);
}

test "no events after unregister" {
    var queue = try platform.EventQueue.init();
    defer queue.close() catch {};
    var loop = EventLoop.init(&queue);

    var listener = try platform.TcpListener.init(utils.localhost);
    defer listener.deinit();

    try queue.eventQueue.register(&listener);
    queue.eventQueue.unregister(&listener);

    const client = try utils.connect(listener.address);
    defer _ = sys.close(client);

    var events: [1]Event = undefined;
    try testing.expectEqual(0, try queue.eventQueue.wait(&events, 100, &loop));
}

test "close unregisters" {
    var queue = try platform.EventQueue.init();
    defer queue.close() catch {};
    var recorder: utils.Recorder = .{};

    var listener = try platform.TcpListener.init(utils.localhost);
    try queue.eventQueue.register(&listener);
    var events: [1]Event = undefined;
    _ = try queue.eventQueue.wait(&events, 0, &recorder);

    try listener.tcpListener.close();

    try testing.expectEqual(&listener.source, recorder.removed);
}

test "client dropped when no FD left" {
    var queue = try platform.EventQueue.init();
    defer queue.close() catch {};
    var loop = EventLoop.init(&queue);

    var listener = try platform.TcpListener.init(utils.localhost);
    defer listener.deinit();
    try queue.eventQueue.register(&listener);

    const client = try utils.connect(listener.address);
    defer _ = sys.close(client);
    var events: [1]Event = undefined;
    try testing.expectEqual(1, try queue.eventQueue.wait(&events, 1000, &loop));

    const limit = try blockFds();
    defer _ = sys.setrlimit(sys.RLIMIT.NOFILE, &limit);

    var socket: platform.TcpSocket = .{};
    try testing.expectError(error.NoFds, listener.tcpListener.accept(&socket));
    try testing.expectEqual(0, try queue.eventQueue.wait(&events, 100, &loop));
    // Dropping the client may not leave an FD free, because the next client could not be dropped then.
    try testing.expectEqual(-1, sys.socket(sys.AF.INET, sys.SOCK.STREAM, 0));
}

// Lowers the limit so that no new FD can be opened, and returns the old one. Open FDs keep working.
fn blockFds() !sys.Rlimit {
    var limit: sys.Rlimit = undefined;
    try testing.expectEqual(0, sys.getrlimit(sys.RLIMIT.NOFILE, &limit));

    // The kernel always hands out the lowest free number, and refuses numbers from the limit on.
    const lowestFree = sys.socket(sys.AF.INET, sys.SOCK.STREAM, 0);
    try testing.expect(lowestFree >= 0);
    _ = sys.close(lowestFree);

    try testing.expectEqual(0, sys.setrlimit(sys.RLIMIT.NOFILE, &.{ .cur = @intCast(lowestFree), .max = limit.max }));
    return limit;
}
