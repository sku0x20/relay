const builtin = @import("builtin");

// What the shared tests need from the platform they run on.
pub const platform = switch (builtin.os.tag) {
    .macos => @import("darwin/platform.zig"),
    .linux => @import("linux/platform.zig"),
    else => @compileError("unsupported platform"),
};
