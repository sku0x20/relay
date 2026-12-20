const sys = @import("sys.zig");
const utils = @import("utils.zig");
const DarwinTcpSocket = @import("TcpSocket.zig");
const TcpListener = @import("../tcp/TcpListener.zig");
const TcpSocket = @import("../tcp/TcpSocket.zig");
const downcast = @import("../polymorphism/downcast.zig").downcast;
const SocketAddress = @import("../SocketAddress.zig");
const check = utils.check;

const DarwinTcpListener = @This();

socket: i32,
address: SocketAddress,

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

// On macOS the accepted socket is nonblocking already, because it copies that from the listener.
pub fn accept(self: *const DarwinTcpListener, socket: *TcpSocket) TcpListener.Error!void {
    const connection = sys.accept(self.socket, null, null);
    check(connection) catch |err| return switch (err) {
        error.Again => error.Again,
        else => error.Unexpected,
    };
    // Safe, because macOS listeners are only ever used with macOS sockets.
    downcast(DarwinTcpSocket, socket).socket = connection;
}

pub fn close(self: *DarwinTcpListener) !void {
    try check(sys.close(self.socket));
}
