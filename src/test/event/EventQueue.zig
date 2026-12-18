const testing = @import("std").testing;
const platform = @import("../platform.zig").platform;
const sys = platform.sys;

const Event = @import("../../main/event/Event.zig").Event;
const EventQueue = @import("../../main/event/EventQueue.zig");
const EventSource = @import("../../main/event/EventSource.zig");
const RemoveCallback = @import("../../main/event/RemoveCallback.zig");
const SocketAddress = @import("../../main/SocketAddress.zig");
const implement = @import("../../main/polymorphism/implement.zig").implement;

const StubSource = struct {
    source: EventSource = implement(StubSource, EventSource),

    pub fn add(_: *StubSource, _: *EventQueue) EventQueue.Error!void {}
    pub fn remove(_: *StubSource, _: *EventQueue) void {}
    pub fn onEvent(_: *StubSource, _: *const Event) void {}
};

const StubRemover = struct {
    callback: RemoveCallback = implement(StubRemover, RemoveCallback),

    pub fn onRemove(_: *StubRemover, _: *const EventSource) void {}
};

var noRemove: StubRemover = .{};

test "no events when nothing ready" {
    var queue = try platform.EventQueue.init();
    defer queue.close() catch {};

    var events: [1]Event = undefined;
    try testing.expectEqual(0, try queue.eventQueue.wait(&events, 0, &noRemove));
}

test "one event per ready source" {
    // TODO: remove once there is a UdpSocket for Linux.
    if (!@hasDecl(platform, "UdpSocket")) return error.SkipZigTest;

    var queue = try platform.EventQueue.init();
    defer queue.close() catch {};

    const localhost: SocketAddress = .{ .addr = 0x7f000001, .port = 0 };
    var sender = try platform.UdpSocket.init(localhost);
    defer sender.deinit();
    var first = try platform.UdpSocket.init(localhost);
    defer first.deinit();
    var second = try platform.UdpSocket.init(localhost);
    defer second.deinit();
    try queue.eventQueue.register(&first);
    try queue.eventQueue.register(&second);

    var payload = "hi".*;
    try sender.send(&.{ .data = &payload, .len = payload.len, .peer = first.address });
    try sender.send(&.{ .data = &payload, .len = payload.len, .peer = second.address });

    var events: [3]Event = undefined;
    // Datagrams arrive after `send` returns, so the first waits can see fewer than both.
    for (0..100) |_| {
        if (try queue.eventQueue.wait(&events, 0, &noRemove) == 2) break;
        try testing.io.sleep(.fromMilliseconds(1), .awake);
    } else return error.Timeout;

    // The kernel does not promise an order.
    const a = events[0].source();
    const b = events[1].source();
    try testing.expect((a == &first.source and b == &second.source) or (a == &second.source and b == &first.source));
}

test "wait returns after wake" {
    var queue = try platform.EventQueue.init();
    defer queue.close() catch {};

    try queue.eventQueue.wake();

    var events: [1]Event = undefined;
    try testing.expectEqual(1, try queue.eventQueue.wait(&events, 1000, &noRemove));

    // The loop calls every event's source, so the wake's must be callable too.
    events[0].source().onEvent(&events[0]);
}

test "one wake ends one wait" {
    var queue = try platform.EventQueue.init();
    defer queue.close() catch {};
    var events: [1]Event = undefined;

    try queue.eventQueue.wake();
    _ = try queue.eventQueue.wait(&events, 1000, &noRemove);

    try testing.expectEqual(0, try queue.eventQueue.wait(&events, 0, &noRemove));
}

test "wakes again after earlier wake" {
    var queue = try platform.EventQueue.init();
    defer queue.close() catch {};
    var events: [1]Event = undefined;

    try queue.eventQueue.wake();
    _ = try queue.eventQueue.wait(&events, 1000, &noRemove);
    try queue.eventQueue.wake();

    try testing.expectEqual(1, try queue.eventQueue.wait(&events, 1000, &noRemove));
}

fn onAlarm(_: c_int) callconv(.c) void {}

test "no events when signal interrupts wait" {
    var queue = try platform.EventQueue.init();
    defer queue.close() catch {};

    _ = sys.signal(sys.SIG.ALRM, onAlarm);
    defer _ = sys.signal(sys.SIG.ALRM, sys.SIG.DFL);
    // Repeats, so an alarm that fires before `wait` sleeps cannot hang the test.
    _ = sys.ualarm(10_000, 10_000);
    defer _ = sys.ualarm(0, 0);

    var events: [1]Event = undefined;
    try testing.expectEqual(0, try queue.eventQueue.wait(&events, null, &noRemove));
}

const Recorder = struct {
    removeCallback: RemoveCallback = implement(Recorder, RemoveCallback),
    removed: ?*const EventSource = null,

    pub fn onRemove(self: *Recorder, source: *const EventSource) void {
        self.removed = source;
    }
};

test "unregister calls remove callback" {
    var queue = try platform.EventQueue.init();
    defer queue.close() catch {};
    var recorder: Recorder = .{};
    var stub: StubSource = .{};

    var events: [1]Event = undefined;
    _ = try queue.eventQueue.wait(&events, 0, &recorder);
    queue.eventQueue.unregister(&stub);

    try testing.expectEqual(&stub.source, recorder.removed);
}
