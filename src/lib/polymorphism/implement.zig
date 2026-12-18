const downcast = @import("downcast.zig").downcast;

/// Makes an `Interface` whose functions are the functions of `T` that have the same names.
/// `T` must hold it in a field, because that is how a call finds its way back to the `T`.
pub fn implement(comptime T: type, comptime Interface: type) Interface {
    return .{ .vtable = &struct {
        const vtable = fill(T, Interface);
    }.vtable };
}

fn fill(comptime T: type, comptime Interface: type) Interface.VTable {
    const info = @typeInfo(Interface.VTable).@"struct";
    var vtable: Interface.VTable = undefined;
    for (info.field_names, info.field_types) |name, F| {
        @field(vtable, name) = wrap(T, Interface, name, @typeInfo(F).pointer.child);
    }
    return vtable;
}

fn wrap(comptime T: type, comptime I: type, comptime name: []const u8, comptime F: type) *const F {
    const info = @typeInfo(F).@"fn";
    const P = info.param_types;
    const R = info.return_type.?;
    const call = @field(T, name);
    // Zig cannot generate a parameter list, so each number of parameters needs its own case.
    return switch (P.len) {
        1 => &struct {
            fn f(i: *I) R {
                return call(downcast(T, i));
            }
        }.f,
        2 => &struct {
            fn f(i: *I, a: P[1].?) R {
                return call(downcast(T, i), a);
            }
        }.f,
        4 => &struct {
            fn f(i: *I, a: P[1].?, b: P[2].?, c: P[3].?) R {
                return call(downcast(T, i), a, b, c);
            }
        }.f,
        else => @compileError("add a case for this number of parameters"),
    };
}
