const sys = @import("sys.zig");
const utils = @import("utils.zig");
const LinuxTcpSocket = @import("TcpSocket.zig");
const Event = @import("../event/Event.zig");
const EventQueue = @import("../event/EventQueue.zig");
const EventSource = @import("../event/EventSource.zig");
const TcpListener = @import("../tcp/TcpListener.zig");
const TcpListenerCallback = @import("../tcp/TcpListenerCallback.zig");
const TcpSocket = @import("../tcp/TcpSocket.zig");
const downcast = @import("../polymorphism/downcast.zig").downcast;
const implement = @import("../polymorphism/implement.zig").implement;
const SocketAddress = @import("../SocketAddress.zig");
const check = utils.check;

const LinuxTcpListener = @This();

socket: i32,
// Closed to make room for one more `accept` when no FD is left, see `dropClient`.
spareFd: i32,
address: SocketAddress,
tcpListener: TcpListener = implement(LinuxTcpListener, TcpListener),
source: EventSource = implement(LinuxTcpListener, EventSource),
callback: ?*TcpListenerCallback = null,
queue: ?*EventQueue = null,

pub fn init(socketAddress: SocketAddress) !LinuxTcpListener {
    const socket = sys.socket(sys.AF.INET, sys.SOCK.STREAM | sys.SOCK.NONBLOCK, 0);
    try check(socket);
    errdefer _ = sys.close(socket);

    var addr = utils.toSockaddr(socketAddress);
    var len: u32 = @sizeOf(sys.SockaddrIn);

    try check(sys.bind(socket, &addr, len));
    try check(sys.listen(socket, sys.BACKLOG_MAX));
    try check(sys.getsockname(socket, &addr, &len));

    const spareFd = openSpare();
    try check(spareFd);

    return .{
        .socket = socket,
        .spareFd = spareFd,
        .address = utils.fromSockaddr(addr),
    };
}

pub fn setCallback(self: *LinuxTcpListener, callback: *TcpListenerCallback) void {
    self.callback = callback;
}

pub fn accept(self: *LinuxTcpListener, socket: *TcpSocket) TcpListener.Error!void {
    // `dropClient` could not get it back, because another thread or process was faster.
    if (self.spareFd == -1) self.spareFd = openSpare();

    // Linux does not copy nonblocking from the listener, so it has to be asked for.
    const connection = sys.accept4(self.socket, null, null, sys.SOCK.NONBLOCK);
    listenerCheck(connection) catch |err| {
        if (err == error.NoFds) self.dropClient();
        return err;
    };
    // Safe, because Linux listeners are only ever used with Linux sockets.
    downcast(LinuxTcpSocket, socket).socket = connection;
}

// macOS drops the client by itself when no FD is left. Linux keeps it waiting and reports the listener again and again,
// so the loop would spin. The only way to drop a client on Linux is to accept it, which needs an FD.
fn dropClient(self: *LinuxTcpListener) void {
    _ = sys.close(self.spareFd);
    _ = sys.close(sys.accept4(self.socket, null, null, 0));
    self.spareFd = openSpare();
}

// An eventfd, because it needs nothing else, such as a file or a port.
fn openSpare() i32 {
    return sys.eventfd(0, 0);
}

pub fn add(self: *LinuxTcpListener, queue: *EventQueue) EventQueue.Error!void {
    try utils.addRead(queue, self.socket, &self.source);
    self.queue = queue;
}

pub fn remove(self: *LinuxTcpListener, queue: *EventQueue) void {
    utils.remove(queue, self.socket);
    self.queue = null;
}

// The kernel reports a listener as readable when a connection is waiting.
pub fn onEvent(self: *LinuxTcpListener, _: *const Event) void {
    // Must be set before the listener is registered. Ignoring a missing one would make the loop spin,
    // because the kernel reports the listener again until its connections are accepted.
    self.callback.?.onAcceptable(self);
}

pub fn close(self: *LinuxTcpListener) TcpListener.Error!void {
    if (self.queue) |queue| queue.unregister(self);
    _ = sys.close(self.spareFd);
    try listenerCheck(sys.close(self.socket));
}

pub fn deinit(self: *LinuxTcpListener) void {
    self.close() catch {};
}

fn listenerCheck(rc: anytype) TcpListener.Error!void {
    check(rc) catch |err| return switch (err) {
        error.Again => error.Again,
        error.NoFds => error.NoFds,
        else => error.Unexpected,
    };
}
