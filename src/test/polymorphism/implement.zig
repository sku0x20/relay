const testing = @import("std").testing;
const implement = @import("../../main/polymorphism/implement.zig").implement;

const Shape = struct {
    vtable: *const VTable,

    pub const VTable = struct {
        area: *const fn (self: *Shape) error{Empty}!u32,
        resize: *const fn (self: *Shape, width: u32, height: u32, border: u32) void,
    };
};

const Named = struct {
    vtable: *const VTable,

    pub const VTable = struct {
        rename: *const fn (self: *Named, name: u8) void,
    };
};

const Labelled = struct {
    vtable: *const VTable,
    named: Named,

    pub const VTable = struct {
        clear: *const fn (self: *Labelled) void,
    };
};

const Rect = struct {
    width: u32 = 0,
    height: u32 = 0,
    border: u32 = 0,
    name: u8 = 'a',
    shape: Shape = .{ .vtable = &implement(Rect, "shape") },
    labelled: Labelled = .{
        .vtable = &implement(Rect, "labelled"),
        .named = .{ .vtable = &implement(Rect, "labelled.named") },
    },

    pub fn area(self: *const Rect) error{Empty}!u32 {
        if (self.width == 0) return error.Empty;
        return self.width * self.height;
    }

    pub fn resize(self: *Rect, width: u32, height: u32, border: u32) void {
        self.width = width;
        self.height = height;
        self.border = border;
    }

    pub fn rename(self: *Rect, name: u8) void {
        self.name = name;
    }

    pub fn clear(self: *Rect) void {
        self.name = 0;
    }
};

test "result returned to caller" {
    var rect: Rect = .{ .width = 2, .height = 3 };

    try testing.expectEqual(6, try rect.shape.vtable.area(&rect.shape));
}

test "error returned to caller" {
    var rect: Rect = .{};

    try testing.expectError(error.Empty, rect.shape.vtable.area(&rect.shape));
}

test "arguments passed in order" {
    var rect: Rect = .{};

    rect.shape.vtable.resize(&rect.shape, 1, 2, 3);

    try testing.expectEqual(1, rect.width);
    try testing.expectEqual(2, rect.height);
    try testing.expectEqual(3, rect.border);
}

test "second interface reaches same struct" {
    var rect: Rect = .{};

    rect.labelled.vtable.clear(&rect.labelled);

    try testing.expectEqual(0, rect.name);
}

test "nested interface reaches outer struct" {
    var rect: Rect = .{};

    rect.labelled.named.vtable.rename(&rect.labelled.named, 'b');

    try testing.expectEqual('b', rect.name);
}
