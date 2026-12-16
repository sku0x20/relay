const testing = @import("std").testing;
const utils = @import("../../main/darwin/utils.zig");

const Event = @import("../../main/event/Event.zig").Event;
const EventCallback = @import("../../main/event/Event.zig").EventCallback;
const EventLoop = @import("../../main/event/EventLoop.zig");
const EventQueue = @import("../../main/event/EventQueue.zig");

const FakeQueue = struct {
    eventQueue: EventQueue = .{ .vtable = &.{ .wait = wait, .wake = wake } },
    ready: []const *EventCallback,

    fn wait(eventQueue: *EventQueue, events: []Event, _: ?u32) EventQueue.Error!usize {
        const self: *FakeQueue = @fieldParentPtr("eventQueue", eventQueue);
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

    fn wake(_: *EventQueue) EventQueue.Error!void {}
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
