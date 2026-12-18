const testing = @import("std").testing;
const utils = @import("../../main/darwin/utils.zig");

const Event = @import("../../main/event/Event.zig").Event;
const EventLoop = @import("../../main/event/EventLoop.zig");
const EventQueue = @import("../../main/event/EventQueue.zig");
const EventSource = @import("../../main/event/EventSource.zig");
const RemoveCallback = @import("../../main/event/RemoveCallback.zig");
const implement = @import("../../main/polymorphism/implement.zig").implement;

const FakeQueue = struct {
    eventQueue: EventQueue = implement(FakeQueue, EventQueue),
    ready: []const ?*EventSource,
    woken: bool = false,
    removeCallback: ?*RemoveCallback = null,

    pub fn wait(self: *FakeQueue, events: []Event, _: ?u32, removeCallback: *RemoveCallback) EventQueue.Error!usize {
        self.removeCallback = removeCallback;
        for (self.ready, events[0..self.ready.len]) |source, *event| {
            event.* = utils.toEvent(&.{
                .ident = 0,
                .filter = 0,
                .flags = 0,
                .fflags = 0,
                .data = 0,
                .udata = source,
            }).*;
        }
        return self.ready.len;
    }

    pub fn wake(self: *FakeQueue) EventQueue.Error!void {
        self.woken = true;
    }

    pub fn register(_: *FakeQueue, _: *EventSource) EventQueue.Error!void {}

    pub fn unregister(self: *FakeQueue, source: *EventSource) void {
        self.removeCallback.?.onRemove(source);
    }
};

const Counter = struct {
    source: EventSource = implement(Counter, EventSource),
    calls: usize = 0,

    pub fn add(_: *Counter, _: *EventQueue) EventQueue.Error!void {}
    pub fn remove(_: *Counter, _: *EventQueue) void {}

    pub fn onEvent(self: *Counter, _: *const Event) void {
        self.calls += 1;
    }
};

test "each ready source called once" {
    var first: Counter = .{};
    var second: Counter = .{};
    var queue: FakeQueue = .{ .ready = &.{ &first.source, &second.source } };
    var loop: EventLoop = .{ .queue = &queue.eventQueue };

    try loop.runOnce(0);

    try testing.expectEqual(1, first.calls);
    try testing.expectEqual(1, second.calls);
}

test "event without source skipped" {
    var counter: Counter = .{};
    var queue: FakeQueue = .{ .ready = &.{ null, &counter.source } };
    var loop: EventLoop = .{ .queue = &queue.eventQueue };

    try loop.runOnce(0);

    try testing.expectEqual(1, counter.calls);
}

const Stopper = struct {
    source: EventSource = implement(Stopper, EventSource),
    loop: *EventLoop = undefined,
    calls: usize = 0,

    pub fn add(_: *Stopper, _: *EventQueue) EventQueue.Error!void {}
    pub fn remove(_: *Stopper, _: *EventQueue) void {}

    pub fn onEvent(self: *Stopper, _: *const Event) void {
        self.calls += 1;
        if (self.calls == 3) self.loop.stop() catch unreachable;
    }
};

test "runs until stopped" {
    var stopper: Stopper = .{};
    var queue: FakeQueue = .{ .ready = &.{&stopper.source} };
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
    var queue: FakeQueue = .{ .ready = &.{&counter.source} };
    var loop: EventLoop = .{ .queue = &queue.eventQueue };

    try loop.stop();
    try loop.run();

    try testing.expectEqual(0, counter.calls);
}

const Remover = struct {
    source: EventSource = implement(Remover, EventSource),
    queue: *EventQueue = undefined,
    target: *EventSource,

    pub fn add(_: *Remover, _: *EventQueue) EventQueue.Error!void {}
    pub fn remove(_: *Remover, _: *EventQueue) void {}

    pub fn onEvent(self: *Remover, _: *const Event) void {
        self.queue.unregister(self.target);
    }
};

test "only unregistered source skipped" {
    var removed: Counter = .{};
    var kept: Counter = .{};
    var remover: Remover = .{ .target = &removed.source };
    var queue: FakeQueue = .{ .ready = &.{ &remover.source, &removed.source, &kept.source, &removed.source } };
    remover.queue = &queue.eventQueue;
    var loop: EventLoop = .{ .queue = &queue.eventQueue };

    try loop.runOnce(0);

    try testing.expectEqual(0, removed.calls);
    try testing.expectEqual(1, kept.calls);
}
