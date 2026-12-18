const testing = @import("std").testing;
const downcast = @import("../../main/polymorphism/downcast.zig").downcast;

const Inner = struct { id: u32 = 0 };
const Outer = struct { id: u32 = 0, inner: Inner = .{} };

const Holder = struct {
    first: Inner = .{},
    second: Inner = .{},
    outer: Outer = .{},
};

// Two fields of the same type, because only one of them can be at the start of the struct.
test "each field reaches its struct" {
    var holder: Holder = .{};

    try testing.expectEqual(&holder, downcast(Holder, "first", &holder.first));
    try testing.expectEqual(&holder, downcast(Holder, "second", &holder.second));
}

test "nested field reaches outer struct" {
    var holder: Holder = .{};

    try testing.expectEqual(&holder, downcast(Holder, "outer.inner", &holder.outer.inner));
}
