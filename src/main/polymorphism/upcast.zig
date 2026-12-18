const fieldOf = @import("downcast.zig").fieldOf;

/// Gets the `Interface` inside the struct `ptr` points to. If `ptr` already points to an `Interface`,
/// it is returned as it is, because common code often has only the interface.
/// A const `ptr` gives a const result.
pub inline fn upcast(comptime Interface: type, ptr: anytype) if (@typeInfo(@TypeOf(ptr)).pointer.attrs.@"const") *const Interface else *Interface {
    const T = @typeInfo(@TypeOf(ptr)).pointer.child;
    if (T == Interface) return ptr;
    return &@field(ptr, fieldOf(T, Interface));
}
