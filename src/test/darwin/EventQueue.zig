const testing = @import("std").testing;
const sys = @import("../../main/darwin/sys.zig");

const DarwinEventQueue = @import("../../main/darwin/EventQueue.zig");
const Event = @import("../../main/event/Event.zig").Event;
const EventCallback = @import("../../main/event/Event.zig").EventCallback;
const EventQueue = @import("../../main/event/EventQueue.zig");
const EventSource = @import("../../main/event/EventSource.zig");
const RemoveCallback = @import("../../main/event/RemoveCallback.zig");
const implement = @import("../../main/polymorphism/implement.zig").implement;

const StubSource = struct {
    source: EventSource = .{
        .vtable = &implement(StubSource, "source"),
        .callback = .{ .vtable = &implement(StubSource, "source.callback") },
    },

    pub fn add(_: *StubSource, _: *EventQueue) EventQueue.Error!void {}
    pub fn remove(_: *StubSource, _: *EventQueue) void {}
    pub fn onEvent(_: *StubSource, _: *const Event) void {}
};

const StubRemover = struct {
    callback: RemoveCallback = .{ .vtable = &implement(StubRemover, "callback") },

    pub fn onRemove(_: *StubRemover, _: *const EventCallback) void {}
};

var noRemove: StubRemover = .{};

fn trigger(kq: i32, ident: usize, callback: *EventCallback) !void {
    var change = [_]sys.Kevent{.{
        .ident = ident,
        .filter = sys.USER.FILTER,
        .flags = sys.EV.ADD,
        .fflags = 0,
        .data = 0,
        .udata = callback,
    }};
    try testing.expectEqual(0, sys.kevent(kq, &change, change.len, null, 0, null));
    change[0].fflags = sys.USER.TRIGGER;
    try testing.expectEqual(0, sys.kevent(kq, &change, change.len, null, 0, null));
}

test "no events when nothing ready" {
    var queue = try DarwinEventQueue.init();
    defer queue.close() catch {};

    var events: [1]Event = undefined;
    try testing.expectEqual(0, try queue.eventQueue.wait(&events, 0, &noRemove.callback));
}

test "one event per ready callback" {
    var queue = try DarwinEventQueue.init();
    defer queue.close() catch {};

    var first: StubSource = .{};
    var second: StubSource = .{};
    try trigger(queue.kq, 1, &first.source.callback);
    try trigger(queue.kq, 2, &second.source.callback);

    var events: [3]Event = undefined;
    try testing.expectEqual(2, try queue.eventQueue.wait(&events, null, &noRemove.callback));

    // kqueue does not promise an order.
    const a = events[0].callback();
    const b = events[1].callback();
    try testing.expect((a == &first.source.callback and b == &second.source.callback) or (a == &second.source.callback and b == &first.source.callback));
}

test "wait returns after wake" {
    var queue = try DarwinEventQueue.init();
    defer queue.close() catch {};

    try queue.eventQueue.wake();

    var events: [1]Event = undefined;
    try testing.expectEqual(1, try queue.eventQueue.wait(&events, 1000, &noRemove.callback));

    // The loop calls every event's callback, so the wake's must be callable too.
    events[0].callback().onEvent(&events[0]);
}

test "one wake ends one wait" {
    var queue = try DarwinEventQueue.init();
    defer queue.close() catch {};
    var events: [1]Event = undefined;

    try queue.eventQueue.wake();
    _ = try queue.eventQueue.wait(&events, 1000, &noRemove.callback);

    try testing.expectEqual(0, try queue.eventQueue.wait(&events, 0, &noRemove.callback));
}

test "wakes again after earlier wake" {
    var queue = try DarwinEventQueue.init();
    defer queue.close() catch {};
    var events: [1]Event = undefined;

    try queue.eventQueue.wake();
    _ = try queue.eventQueue.wait(&events, 1000, &noRemove.callback);
    try queue.eventQueue.wake();

    try testing.expectEqual(1, try queue.eventQueue.wait(&events, 1000, &noRemove.callback));
}

fn onAlarm(_: c_int) callconv(.c) void {}

test "no events when signal interrupts wait" {
    var queue = try DarwinEventQueue.init();
    defer queue.close() catch {};

    _ = sys.signal(sys.SIG.ALRM, onAlarm);
    defer _ = sys.signal(sys.SIG.ALRM, sys.SIG.DFL);
    // Repeats, so an alarm that fires before `wait` sleeps cannot hang the test.
    _ = sys.ualarm(10_000, 10_000);
    defer _ = sys.ualarm(0, 0);

    var events: [1]Event = undefined;
    try testing.expectEqual(0, try queue.eventQueue.wait(&events, null, &noRemove.callback));
}

const Recorder = struct {
    removeCallback: RemoveCallback = .{ .vtable = &implement(Recorder, "removeCallback") },
    removed: ?*const EventCallback = null,

    pub fn onRemove(self: *Recorder, callback: *const EventCallback) void {
        self.removed = callback;
    }
};

test "unregister calls remove callback" {
    var queue = try DarwinEventQueue.init();
    defer queue.close() catch {};
    var recorder: Recorder = .{};
    var stub: StubSource = .{};

    var events: [1]Event = undefined;
    _ = try queue.eventQueue.wait(&events, 0, &recorder.removeCallback);
    queue.eventQueue.unregister(&stub.source);

    try testing.expectEqual(&stub.source.callback, recorder.removed);
}
