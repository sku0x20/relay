const sys = @import("sys.zig");
const utils = @import("utils.zig");
const LinuxTcpSocket = @import("TcpSocket.zig");
const TcpListener = @import("../tcp/TcpListener.zig");
const TcpListenerCallback = @import("../tcp/TcpListenerCallback.zig");
const TcpSocket = @import("../tcp/TcpSocket.zig");
const downcast = @import("../polymorphism/downcast.zig").downcast;
const implement = @import("../polymorphism/implement.zig").implement;
const SocketAddress = @import("../SocketAddress.zig");
const check = utils.check;

const LinuxTcpListener = @This();

socket: i32,
address: SocketAddress,
tcpListener: TcpListener = implement(LinuxTcpListener, TcpListener),
callback: ?*TcpListenerCallback = null,

pub fn init(socketAddress: SocketAddress) !LinuxTcpListener {
    const socket = sys.socket(sys.AF.INET, sys.SOCK.STREAM | sys.SOCK.NONBLOCK, 0);
    try check(socket);
    errdefer _ = sys.close(socket);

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

pub fn setCallback(self: *LinuxTcpListener, callback: *TcpListenerCallback) void {
    self.callback = callback;
}

pub fn accept(self: *const LinuxTcpListener, socket: *TcpSocket) TcpListener.Error!void {
    // Linux does not copy nonblocking from the listener, so it has to be asked for.
    const connection = sys.accept4(self.socket, null, null, sys.SOCK.NONBLOCK);
    try listenerCheck(connection);
    // Safe, because Linux listeners are only ever used with Linux sockets.
    downcast(LinuxTcpSocket, socket).socket = connection;
}

pub fn close(self: *LinuxTcpListener) TcpListener.Error!void {
    try listenerCheck(sys.close(self.socket));
}

pub fn deinit(self: *LinuxTcpListener) void {
    self.close() catch {};
}

fn listenerCheck(rc: anytype) TcpListener.Error!void {
    check(rc) catch |err| return switch (err) {
        error.Again => error.Again,
        else => error.Unexpected,
    };
}
