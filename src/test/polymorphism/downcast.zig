const testing = @import("std").testing;
const downcast = @import("../../main/polymorphism/downcast.zig").downcast;

const First = struct { id: u32 = 0 };
const Second = struct { id: u32 = 0 };

const Holder = struct {
    first: First = .{},
    second: Second = .{},
};

// Checks two fields, because only one of them can be at the start of the struct.
test "each field reaches its struct" {
    var holder: Holder = .{};

    try testing.expectEqual(&holder, downcast(Holder, &holder.first));
    try testing.expectEqual(&holder, downcast(Holder, &holder.second));
}
