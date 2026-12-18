const builtin = @import("builtin");
const relay = @import("relay");

pub const platform = switch (builtin.os.tag) {
    .macos => relay.darwin,
    .linux => relay.linux,
    else => @compileError("unsupported platform"),
};
