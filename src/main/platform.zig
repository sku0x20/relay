const builtin = @import("builtin");

pub const event = switch (builtin.os.tag) {
    .macos => @import("darwin/event.zig"),
    .linux => @import("linux/event.zig"),
    else => @compileError("unsupported platform"),
};
