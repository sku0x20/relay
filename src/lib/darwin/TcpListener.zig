const sys = @import("sys.zig");
const utils = @import("utils.zig");
const DarwinTcpSocket = @import("TcpSocket.zig");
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

const DarwinTcpListener = @This();

socket: i32,
address: SocketAddress,
tcpListener: TcpListener = implement(DarwinTcpListener, TcpListener),
source: EventSource = implement(DarwinTcpListener, EventSource),
callback: ?*TcpListenerCallback = null,
queue: ?*EventQueue = null,

pub fn init(socketAddress: SocketAddress) !DarwinTcpListener {
    const socket = sys.socket(sys.AF.INET, sys.SOCK.STREAM, 0);
    try check(socket);
    errdefer _ = sys.close(socket);

    try utils.setNonblocking(socket);

    var addr = utils.toSockaddr(socketAddress);
    var len: u32 = @sizeOf(sys.SockaddrIn);

    try check(sys.bind(socket, &addr, len));
    try check(sys.listen(socket, sys.BACKLOG_MAX));
    try check(sys.getsockname(socket, &addr, &len));

    return .{
        .socket = socket,
        .address = utils.fromSockaddr(addr),
    };
}

pub fn setCallback(self: *DarwinTcpListener, callback: *TcpListenerCallback) void {
    self.callback = callback;
}

pub fn accept(self: *const DarwinTcpListener, socket: *TcpSocket) TcpListener.Error!void {
    // Already nonblocking: macOS copies that from the listener.
    const connection = sys.accept(self.socket, null, null);
    try listenerCheck(connection);
    // Safe, because macOS listeners are only ever used with macOS sockets.
    downcast(DarwinTcpSocket, socket).socket = connection;
}

pub fn add(self: *DarwinTcpListener, queue: *EventQueue) EventQueue.Error!void {
    utils.changeRead(queue, self.socket, &self.source, sys.EV.ADD) catch return error.Unexpected;
    self.queue = queue;
}

pub fn remove(self: *DarwinTcpListener, queue: *EventQueue) void {
    utils.changeRead(queue, self.socket, &self.source, sys.EV.DELETE) catch {};
    self.queue = null;
}

// The kernel reports a listener as readable when a connection is waiting.
pub fn onEvent(self: *DarwinTcpListener, _: *const Event) void {
    // Must be set before the listener is registered. Ignoring a missing one would make the loop spin,
    // because the kernel reports the listener again until its connections are accepted.
    self.callback.?.onAcceptable(self);
}

pub fn close(self: *DarwinTcpListener) TcpListener.Error!void {
    if (self.queue) |queue| queue.unregister(self);
    try listenerCheck(sys.close(self.socket));
}

pub fn deinit(self: *DarwinTcpListener) void {
    self.close() catch {};
}

fn listenerCheck(rc: anytype) TcpListener.Error!void {
    check(rc) catch |err| return switch (err) {
        error.Again => error.Again,
        error.NoFds => error.NoFds,
        else => error.Unexpected,
    };
}
