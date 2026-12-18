const std = @import("std");
const sys = @import("../../main/linux/sys.zig");

fn add(ep: c_int, fd: c_int, events: u32, data: u64) c_int {
    return sys.epoll_ctl(ep, sys.EPOLL.CTL_ADD, fd, &.{ .events = events, .data = data });
}

// an eventfd is a counter in the kernel: writing adds to it, and it is readable while above 0.
fn signalFd(fd: c_int) !void {
    const one: u64 = 1;
    try std.testing.expectEqual(8, sys.write(fd, &one, 8));
}

test "epoll opens and closes" {
    const ep = sys.epoll_create1(0);
    try std.testing.expect(ep >= 0);
    try std.testing.expectEqual(0, sys.close(ep));
}

test "data returned with each event" {
    const ep = sys.epoll_create1(0);
    defer _ = sys.close(ep);
    const first = sys.eventfd(0, 0);
    defer _ = sys.close(first);
    const second = sys.eventfd(0, 0);
    defer _ = sys.close(second);

    // epoll has one data field per FD, like udata. The kernel never reads it.
    const big: u64 = 0x1122334455667788;
    try std.testing.expectEqual(0, add(ep, first, sys.EPOLL.IN, big));
    try std.testing.expectEqual(0, add(ep, second, sys.EPOLL.IN, big + 1));
    try signalFd(first);
    try signalFd(second);

    // two events, so a wrong struct size would garble the second one.
    var events: [3]sys.EpollEvent = undefined;
    try std.testing.expectEqual(2, sys.epoll_wait(ep, &events, events.len, 0));
    try std.testing.expectEqual(big + big + 1, events[0].data + events[1].data);
    try std.testing.expect(events[0].data != events[1].data);
}

test "reported until read" {
    const ep = sys.epoll_create1(0);
    defer _ = sys.close(ep);
    const fd = sys.eventfd(0, 0);
    defer _ = sys.close(fd);

    try std.testing.expectEqual(0, add(ep, fd, sys.EPOLL.IN, 0));
    try signalFd(fd);

    // level-triggered by default, like kqueue.
    var events: [1]sys.EpollEvent = undefined;
    try std.testing.expectEqual(1, sys.epoll_wait(ep, &events, events.len, 0));
    try std.testing.expectEqual(1, sys.epoll_wait(ep, &events, events.len, 0));
}

test "reported once per write with ET" {
    const ep = sys.epoll_create1(0);
    defer _ = sys.close(ep);
    const fd = sys.eventfd(0, 0);
    defer _ = sys.close(fd);

    try std.testing.expectEqual(0, add(ep, fd, sys.EPOLL.IN | sys.EPOLL.ET, 0));

    // never read, so the counter stays above 0, but each write is still news.
    var events: [1]sys.EpollEvent = undefined;
    for (0..2) |_| {
        try signalFd(fd);
        try std.testing.expectEqual(1, sys.epoll_wait(ep, &events, events.len, 0));
        try std.testing.expectEqual(0, sys.epoll_wait(ep, &events, events.len, 0));
    }
}

test "EEXIST when FD added twice" {
    const ep = sys.epoll_create1(0);
    defer _ = sys.close(ep);
    const fd = sys.eventfd(0, 0);
    defer _ = sys.close(fd);

    // kqueue has a registration for READ and another for WRITE. epoll has one per FD.
    try std.testing.expectEqual(0, add(ep, fd, sys.EPOLL.IN, 0));
    const rc = add(ep, fd, sys.EPOLL.OUT, 0);
    try std.testing.expectEqual(-1, rc);
    try std.testing.expectEqual(sys.E.EXIST, sys.errno(rc));
}

test "MOD replaces events and data" {
    const ep = sys.epoll_create1(0);
    defer _ = sys.close(ep);
    const fd = sys.eventfd(1, 0);
    defer _ = sys.close(fd);

    try std.testing.expectEqual(0, add(ep, fd, sys.EPOLL.IN, 1));
    try std.testing.expectEqual(0, sys.epoll_ctl(ep, sys.EPOLL.CTL_MOD, fd, &.{ .events = sys.EPOLL.OUT, .data = 2 }));

    var events: [1]sys.EpollEvent = undefined;
    try std.testing.expectEqual(1, sys.epoll_wait(ep, &events, events.len, 0));
    // still readable, but IN is no longer asked for.
    try std.testing.expectEqual(sys.EPOLL.OUT, events[0].events);
    try std.testing.expectEqual(2, events[0].data);
}

test "read and write reported as one event" {
    const ep = sys.epoll_create1(0);
    defer _ = sys.close(ep);
    const fd = sys.eventfd(1, 0);
    defer _ = sys.close(fd);

    try std.testing.expectEqual(0, add(ep, fd, sys.EPOLL.IN | sys.EPOLL.OUT, 0));

    // kqueue reports these as two events.
    var events: [2]sys.EpollEvent = undefined;
    try std.testing.expectEqual(1, sys.epoll_wait(ep, &events, events.len, 0));
    try std.testing.expectEqual(sys.EPOLL.IN | sys.EPOLL.OUT, events[0].events);
}

test "no events after DEL" {
    const ep = sys.epoll_create1(0);
    defer _ = sys.close(ep);
    const fd = sys.eventfd(1, 0);
    defer _ = sys.close(fd);

    try std.testing.expectEqual(0, add(ep, fd, sys.EPOLL.IN, 0));
    try std.testing.expectEqual(0, sys.epoll_ctl(ep, sys.EPOLL.CTL_DEL, fd, null));

    var events: [1]sys.EpollEvent = undefined;
    try std.testing.expectEqual(0, sys.epoll_wait(ep, &events, events.len, 0));
}

test "ENOENT when FD never added" {
    const ep = sys.epoll_create1(0);
    defer _ = sys.close(ep);
    const fd = sys.eventfd(0, 0);
    defer _ = sys.close(fd);

    const rc = sys.epoll_ctl(ep, sys.EPOLL.CTL_DEL, fd, null);
    try std.testing.expectEqual(-1, rc);
    try std.testing.expectEqual(sys.E.NOENT, sys.errno(rc));
}

test "close removes registration" {
    const ep = sys.epoll_create1(0);
    defer _ = sys.close(ep);
    const fd = sys.eventfd(1, 0);

    try std.testing.expectEqual(0, add(ep, fd, sys.EPOLL.IN, 0));
    try std.testing.expectEqual(0, sys.close(fd));

    var events: [1]sys.EpollEvent = undefined;
    try std.testing.expectEqual(0, sys.epoll_wait(ep, &events, events.len, 0));
}

fn onAlarm(_: c_int) callconv(.c) void {}

test "EINTR when signal interrupts wait" {
    const ep = sys.epoll_create1(0);
    defer _ = sys.close(ep);

    _ = sys.signal(sys.SIG.ALRM, onAlarm);
    defer _ = sys.signal(sys.SIG.ALRM, sys.SIG.DFL);
    // repeats, so an alarm that fires before epoll_wait sleeps cannot hang the test.
    _ = sys.ualarm(10_000, 10_000);
    defer _ = sys.ualarm(0, 0);

    // signal() asks for interrupted calls to be restarted, but epoll_wait never is.
    var events: [1]sys.EpollEvent = undefined;
    const rc = sys.epoll_wait(ep, &events, events.len, -1);
    try std.testing.expectEqual(-1, rc);
    try std.testing.expectEqual(sys.E.INTR, sys.errno(rc));
}
