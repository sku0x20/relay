/// Gets the `T` that holds the interface `ptr` points to.
/// Nothing checks that it really is a `T`, so only use this where no other type is possible.
pub inline fn downcast(comptime T: type, ptr: anytype) *T {
    return @fieldParentPtr(fieldOf(T, @typeInfo(@TypeOf(ptr)).pointer.child), ptr);
}

/// The name of the field of `T` that holds an `Interface`.
pub fn fieldOf(comptime T: type, comptime Interface: type) []const u8 {
    const info = @typeInfo(T).@"struct";
    var found: ?[]const u8 = null;
    for (info.field_names, info.field_types) |name, F| {
        if (F != Interface) continue;
        if (found != null) @compileError(@typeName(T) ++ " has two fields of type " ++ @typeName(Interface));
        found = name;
    }
    return found orelse @compileError(@typeName(T) ++ " has no field of type " ++ @typeName(Interface));
}
