const builtin = @import("builtin");

pub const UdpSocket = if (builtin.os.tag.isDarwin())
    @import("../darwin/UdpSocket.zig")
else
    @compileError("UdpSocket: unsupported OS");
