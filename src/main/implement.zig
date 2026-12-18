/// Fills the vtable of the interface at `path` with the functions of `T` that have the same names.
/// `path` is a field of `T`, or a field inside one, such as "source.callback".
pub fn implement(comptime T: type, comptime path: []const u8) At(T, path).VTable {
    const Interface = At(T, path);
    const info = @typeInfo(Interface.VTable).@"struct";
    var vtable: Interface.VTable = undefined;
    for (info.field_names, info.field_types) |name, F| {
        @field(vtable, name) = wrap(T, path, name, @typeInfo(F).pointer.child);
    }
    return vtable;
}

fn wrap(comptime T: type, comptime path: []const u8, comptime name: []const u8, comptime F: type) *const F {
    const info = @typeInfo(F).@"fn";
    const P = info.param_types;
    const I = At(T, path);
    const R = info.return_type.?;
    const call = @field(T, name);
    // Zig cannot generate a parameter list, so each number of parameters needs its own case.
    return switch (P.len) {
        1 => &struct {
            fn f(i: *I) R {
                return call(parent(T, path, i));
            }
        }.f,
        2 => &struct {
            fn f(i: *I, a: P[1].?) R {
                return call(parent(T, path, i), a);
            }
        }.f,
        4 => &struct {
            fn f(i: *I, a: P[1].?, b: P[2].?, c: P[3].?) R {
                return call(parent(T, path, i), a, b, c);
            }
        }.f,
        else => @compileError("add a case for this number of parameters"),
    };
}

fn At(comptime T: type, comptime path: []const u8) type {
    const dot = findDot(path) orelse return @FieldType(T, path);
    return At(@FieldType(T, path[0..dot]), path[dot + 1 ..]);
}

inline fn parent(comptime T: type, comptime path: []const u8, ptr: *At(T, path)) *T {
    if (comptime findDot(path)) |dot| {
        const outer = parent(@FieldType(T, path[0..dot]), path[dot + 1 ..], ptr);
        return @fieldParentPtr(path[0..dot], outer);
    }
    return @fieldParentPtr(path, ptr);
}

fn findDot(path: []const u8) ?usize {
    for (path, 0..) |char, i| if (char == '.') return i;
    return null;
}
