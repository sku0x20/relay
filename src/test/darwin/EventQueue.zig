const testing = @import("std").testing;
const sys = @import("../../main/darwin/sys.zig");

const DarwinEventQueue = @import("../../main/darwin/EventQueue.zig");
const Event = @import("../../main/event/Event.zig").Event;
const EventCallback = @import("../../main/event/Event.zig").EventCallback;
const EventQueue = @import("../../main/event/EventQueue.zig");
const EventSource = @import("../../main/event/EventSource.zig");
const RemoveCallback = @import("../../main/event/RemoveCallback.zig");
const implement = @import("../../main/polymorphism/implement.zig").implement;

fn onEvent(_: *EventCallback, _: *const Event) void {}
fn onRemove(_: *RemoveCallback, _: *const EventCallback) void {}

var noRemove: RemoveCallback = .{ .vtable = &.{ .onRemove = onRemove } };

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
    try testing.expectEqual(0, try queue.eventQueue.wait(&events, 0, &noRemove));
}

test "one event per ready callback" {
    var queue = try DarwinEventQueue.init();
    defer queue.close() catch {};

    var first: EventCallback = .{ .vtable = &.{ .onEvent = onEvent } };
    var second: EventCallback = .{ .vtable = &.{ .onEvent = onEvent } };
    try trigger(queue.kq, 1, &first);
    try trigger(queue.kq, 2, &second);

    var events: [3]Event = undefined;
    try testing.expectEqual(2, try queue.eventQueue.wait(&events, null, &noRemove));

    // kqueue does not promise an order.
    const a = events[0].callback();
    const b = events[1].callback();
    try testing.expect((a == &first and b == &second) or (a == &second and b == &first));
}

test "wait returns after wake" {
    var queue = try DarwinEventQueue.init();
    defer queue.close() catch {};

    try queue.eventQueue.wake();

    var events: [1]Event = undefined;
    try testing.expectEqual(1, try queue.eventQueue.wait(&events, 1000, &noRemove));

    // The loop calls every event's callback, so the wake's must be callable too.
    events[0].callback().onEvent(&events[0]);
}

test "one wake ends one wait" {
    var queue = try DarwinEventQueue.init();
    defer queue.close() catch {};
    var events: [1]Event = undefined;

    try queue.eventQueue.wake();
    _ = try queue.eventQueue.wait(&events, 1000, &noRemove);

    try testing.expectEqual(0, try queue.eventQueue.wait(&events, 0, &noRemove));
}

test "wakes again after earlier wake" {
    var queue = try DarwinEventQueue.init();
    defer queue.close() catch {};
    var events: [1]Event = undefined;

    try queue.eventQueue.wake();
    _ = try queue.eventQueue.wait(&events, 1000, &noRemove);
    try queue.eventQueue.wake();

    try testing.expectEqual(1, try queue.eventQueue.wait(&events, 1000, &noRemove));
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
    try testing.expectEqual(0, try queue.eventQueue.wait(&events, null, &noRemove));
}

const Recorder = struct {
    removeCallback: RemoveCallback = .{ .vtable = &implement(Recorder, "removeCallback") },
    removed: ?*const EventCallback = null,

    pub fn onRemove(self: *Recorder, callback: *const EventCallback) void {
        self.removed = callback;
    }
};

fn add(_: *EventSource, _: *EventQueue) EventQueue.Error!void {}
fn remove(_: *EventSource, _: *EventQueue) void {}

test "unregister calls remove callback" {
    var queue = try DarwinEventQueue.init();
    defer queue.close() catch {};
    var recorder: Recorder = .{};
    var source: EventSource = .{ .vtable = &.{ .add = add, .remove = remove }, .callback = .{ .vtable = &.{ .onEvent = onEvent } } };

    var events: [1]Event = undefined;
    _ = try queue.eventQueue.wait(&events, 0, &recorder.removeCallback);
    queue.eventQueue.unregister(&source);

    try testing.expectEqual(&source.callback, recorder.removed);
}
