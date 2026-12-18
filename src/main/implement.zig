/// Fills the vtable of the interface in `field` with the functions of `T` that have the same names.
pub fn implement(comptime T: type, comptime field: []const u8) @FieldType(T, field).VTable {
    const Interface = @FieldType(T, field);
    const info = @typeInfo(Interface.VTable).@"struct";
    var vtable: Interface.VTable = undefined;
    for (info.field_names, info.field_types) |name, F| {
        @field(vtable, name) = wrap(T, field, name, @typeInfo(F).pointer.child);
    }
    return vtable;
}

fn wrap(comptime T: type, comptime field: []const u8, comptime name: []const u8, comptime F: type) *const F {
    const info = @typeInfo(F).@"fn";
    const P = info.param_types;
    const I = @FieldType(T, field);
    const R = info.return_type.?;
    const call = @field(T, name);
    // Zig cannot generate a parameter list, so each number of parameters needs its own case.
    return switch (P.len) {
        1 => &struct {
            fn f(i: *I) R {
                return call(@as(*T, @fieldParentPtr(field, i)));
            }
        }.f,
        2 => &struct {
            fn f(i: *I, a: P[1].?) R {
                return call(@as(*T, @fieldParentPtr(field, i)), a);
            }
        }.f,
        4 => &struct {
            fn f(i: *I, a: P[1].?, b: P[2].?, c: P[3].?) R {
                return call(@as(*T, @fieldParentPtr(field, i)), a, b, c);
            }
        }.f,
        else => @compileError("add a case for this number of parameters"),
    };
}
