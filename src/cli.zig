const std = @import("std");
const app = @import("cli/main.zig");

pub fn main(init: std.process.Init) !void {
    try app.run(init);
}
