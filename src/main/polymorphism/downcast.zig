/// Gets the `T` that holds the interface `ptr` points to.
/// `path` is a field of `T`, or a field inside one, such as "source.callback".
/// Nothing checks that it really is a `T`, so only use this where no other type is possible.
pub inline fn downcast(comptime T: type, comptime path: []const u8, ptr: *At(T, path)) *T {
    if (comptime findDot(path)) |dot| {
        const outer = downcast(@FieldType(T, path[0..dot]), path[dot + 1 ..], ptr);
        return @fieldParentPtr(path[0..dot], outer);
    }
    return @fieldParentPtr(path, ptr);
}

/// The type of the field at `path`.
pub fn At(comptime T: type, comptime path: []const u8) type {
    const dot = findDot(path) orelse return @FieldType(T, path);
    return At(@FieldType(T, path[0..dot]), path[dot + 1 ..]);
}

fn findDot(path: []const u8) ?usize {
    for (path, 0..) |char, i| if (char == '.') return i;
    return null;
}
