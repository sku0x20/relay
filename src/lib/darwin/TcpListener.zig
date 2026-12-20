const sys = @import("sys.zig");
const utils = @import("utils.zig");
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

/// Returns the FD of the next waiting connection, which the caller must close.
/// Nonblocking: `error.Again` means nobody is waiting.
pub fn accept(self: *const DarwinTcpListener) !i32 {
    const connection = sys.accept(self.socket, null, null);
    try check(connection);
    return connection;
}

pub fn close(self: *DarwinTcpListener) !void {
    try check(sys.close(self.socket));
}
