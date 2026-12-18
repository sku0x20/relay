const testing = @import("std").testing;
const utils = @import("../../main/darwin/utils.zig");

const Event = @import("../../main/event/Event.zig").Event;
const EventCallback = @import("../../main/event/Event.zig").EventCallback;
const EventLoop = @import("../../main/event/EventLoop.zig");
const EventQueue = @import("../../main/event/EventQueue.zig");
const EventSource = @import("../../main/event/EventSource.zig");
const RemoveCallback = @import("../../main/event/RemoveCallback.zig");
const implement = @import("../../main/polymorphism/implement.zig").implement;

const FakeQueue = struct {
    eventQueue: EventQueue = .{ .vtable = &implement(FakeQueue, "eventQueue") },
    ready: []const *EventCallback,
    woken: bool = false,
    removeCallback: ?*RemoveCallback = null,

    pub fn wait(self: *FakeQueue, events: []Event, _: ?u32, removeCallback: *RemoveCallback) EventQueue.Error!usize {
        self.removeCallback = removeCallback;
        for (self.ready, events[0..self.ready.len]) |callback, *event| {
            event.* = utils.toEvent(&.{
                .ident = 0,
                .filter = 0,
                .flags = 0,
                .fflags = 0,
                .data = 0,
                .udata = callback,
            }).*;
        }
        return self.ready.len;
    }

    pub fn wake(self: *FakeQueue) EventQueue.Error!void {
        self.woken = true;
    }

    pub fn register(_: *FakeQueue, _: *EventSource) EventQueue.Error!void {}

    pub fn unregister(self: *FakeQueue, source: *EventSource) void {
        self.removeCallback.?.onRemove(&source.callback);
    }
};

const Counter = struct {
    callback: EventCallback = .{ .vtable = &implement(Counter, "callback") },
    calls: usize = 0,

    pub fn onEvent(self: *Counter, _: *const Event) void {
        self.calls += 1;
    }
};

test "each ready callback called once" {
    var first: Counter = .{};
    var second: Counter = .{};
    var queue: FakeQueue = .{ .ready = &.{ &first.callback, &second.callback } };
    var loop: EventLoop = .{ .queue = &queue.eventQueue };

    try loop.runOnce(0);

    try testing.expectEqual(1, first.calls);
    try testing.expectEqual(1, second.calls);
}

const Stopper = struct {
    callback: EventCallback = .{ .vtable = &implement(Stopper, "callback") },
    loop: *EventLoop = undefined,
    calls: usize = 0,

    pub fn onEvent(self: *Stopper, _: *const Event) void {
        self.calls += 1;
        if (self.calls == 3) self.loop.stop() catch unreachable;
    }
};

test "runs until stopped" {
    var stopper: Stopper = .{};
    var queue: FakeQueue = .{ .ready = &.{&stopper.callback} };
    var loop: EventLoop = .{ .queue = &queue.eventQueue };
    stopper.loop = &loop;

    try loop.run();

    try testing.expectEqual(3, stopper.calls);
}

test "stop wakes queue" {
    var queue: FakeQueue = .{ .ready = &.{} };
    var loop: EventLoop = .{ .queue = &queue.eventQueue };

    try loop.stop();

    try testing.expect(queue.woken);
}

test "nothing handled when already stopped" {
    var counter: Counter = .{};
    var queue: FakeQueue = .{ .ready = &.{&counter.callback} };
    var loop: EventLoop = .{ .queue = &queue.eventQueue };

    try loop.stop();
    try loop.run();

    try testing.expectEqual(0, counter.calls);
}

const CountingSource = struct {
    source: EventSource = .{
        .vtable = &implement(CountingSource, "source"),
        .callback = .{ .vtable = &implement(CountingSource, "source.callback") },
    },
    calls: usize = 0,

    pub fn add(_: *CountingSource, _: *EventQueue) EventQueue.Error!void {}
    pub fn remove(_: *CountingSource, _: *EventQueue) void {}

    pub fn onEvent(self: *CountingSource, _: *const Event) void {
        self.calls += 1;
    }
};

const Remover = struct {
    callback: EventCallback = .{ .vtable = &implement(Remover, "callback") },
    queue: *EventQueue = undefined,
    target: *EventSource,

    pub fn onEvent(self: *Remover, _: *const Event) void {
        self.queue.unregister(self.target);
    }
};

test "only unregistered source skipped" {
    var removed: CountingSource = .{};
    var kept: Counter = .{};
    var remover: Remover = .{ .target = &removed.source };
    var queue: FakeQueue = .{ .ready = &.{ &remover.callback, &removed.source.callback, &kept.callback, &removed.source.callback } };
    remover.queue = &queue.eventQueue;
    var loop: EventLoop = .{ .queue = &queue.eventQueue };

    try loop.runOnce(0);

    try testing.expectEqual(0, removed.calls);
    try testing.expectEqual(1, kept.calls);
}
