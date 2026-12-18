const testing = @import("std").testing;
const upcast = @import("../../main/polymorphism/upcast.zig").upcast;

const First = struct { id: u32 = 0 };
const Second = struct { id: u32 = 0 };

const Holder = struct {
    first: First = .{},
    second: Second = .{},
};

test "field of that type found" {
    var holder: Holder = .{};

    try testing.expectEqual(&holder.first, upcast(First, &holder));
    try testing.expectEqual(&holder.second, upcast(Second, &holder));
}

test "works with const pointer" {
    const holder: Holder = .{};

    try testing.expectEqual(&holder.first, upcast(First, &holder));
}

test "interface returned as is" {
    var first: First = .{};

    try testing.expectEqual(&first, upcast(First, &first));
}
