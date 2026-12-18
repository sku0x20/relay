const testing = @import("std").testing;
const utils = @import("../../main/darwin/utils.zig");

const Event = @import("../../main/event/Event.zig").Event;
const EventCallback = @import("../../main/event/Event.zig").EventCallback;
const EventLoop = @import("../../main/event/EventLoop.zig");
const EventQueue = @import("../../main/event/EventQueue.zig");
const EventSource = @import("../../main/event/EventSource.zig");
const RemoveCallback = @import("../../main/event/RemoveCallback.zig");

const FakeQueue = struct {
    eventQueue: EventQueue = .{ .vtable = &.{ .wait = wait, .wake = wake, .register = register, .unregister = unregister } },
    ready: []const *EventCallback,
    woken: bool = false,
    removeCallback: ?*RemoveCallback = null,

    fn wait(eventQueue: *EventQueue, events: []Event, _: ?u32, removeCallback: *RemoveCallback) EventQueue.Error!usize {
        const self: *FakeQueue = @fieldParentPtr("eventQueue", eventQueue);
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

    fn wake(eventQueue: *EventQueue) EventQueue.Error!void {
        const self: *FakeQueue = @fieldParentPtr("eventQueue", eventQueue);
        self.woken = true;
    }

    fn register(_: *EventQueue, _: *EventSource) EventQueue.Error!void {}

    fn unregister(eventQueue: *EventQueue, source: *EventSource) void {
        const self: *FakeQueue = @fieldParentPtr("eventQueue", eventQueue);
        self.removeCallback.?.onRemove(self.removeCallback.?, &source.callback);
    }
};

const Counter = struct {
    callback: EventCallback = .{ .onEvent = onEvent },
    calls: usize = 0,

    fn onEvent(callback: *EventCallback, _: *const Event) void {
        const self: *Counter = @fieldParentPtr("callback", callback);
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
    callback: EventCallback = .{ .onEvent = onEvent },
    loop: *EventLoop = undefined,
    calls: usize = 0,

    fn onEvent(callback: *EventCallback, _: *const Event) void {
        const self: *Stopper = @fieldParentPtr("callback", callback);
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
    source: EventSource = .{ .vtable = &.{ .add = add, .remove = remove }, .callback = .{ .onEvent = onEvent } },
    calls: usize = 0,

    fn add(_: *EventSource, _: *EventQueue) EventQueue.Error!void {}
    fn remove(_: *EventSource, _: *EventQueue) void {}

    fn onEvent(callback: *EventCallback, _: *const Event) void {
        const source: *EventSource = @fieldParentPtr("callback", callback);
        const self: *CountingSource = @fieldParentPtr("source", source);
        self.calls += 1;
    }
};

const Remover = struct {
    callback: EventCallback = .{ .onEvent = onEvent },
    queue: *EventQueue = undefined,
    target: *EventSource,

    fn onEvent(callback: *EventCallback, _: *const Event) void {
        const self: *Remover = @fieldParentPtr("callback", callback);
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
