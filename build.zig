const std = @import("std");

pub fn build(b: *std.Build) void {
    // --- Options ---
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const stress = b.option(bool, "stress", "Also run stress tests") orelse false;

    // --- Library ---
    const lib = b.addModule("relay", .{
        .root_source_file = b.path("src/lib.zig"),
        .target = target,
        .optimize = optimize,
        // macOS always links its system library, Linux only when asked.
        .link_libc = true,
    });

    const gen_lib = b.addExecutable(.{
        .name = "genLib",
        .root_module = b.createModule(.{
            .root_source_file = b.path("tools/genLib.zig"),
            .target = b.graph.host,
        }),
    });

    const run_gen = b.addRunArtifact(gen_lib);
    run_gen.setCwd(b.path("."));
    // It reads a folder the build system does not know about, so a cached run could be out of date.
    run_gen.has_side_effects = true;

    const gen_step = b.step("gen", "Write src/lib.zig from the files in src/lib");
    gen_step.dependOn(&run_gen.step);

    const check_gen = b.addRunArtifact(gen_lib);
    check_gen.addArg("--check");
    check_gen.setCwd(b.path("."));
    check_gen.has_side_effects = true;

    // --- Executable ---
    const exe = b.addExecutable(.{
        .name = "relay",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/cli.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    exe.root_module.addImport("relay", lib);
    b.installArtifact(exe);

    // --- Run ---
    const run_cmd = b.addRunArtifact(exe);
    run_cmd.step.dependOn(b.getInstallStep());
    run_cmd.addPassthruArgs();

    const run_step = b.step("run", "Run relay");
    run_step.dependOn(&run_cmd.step);

    // --- unit tests ---
    const unit_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/test.zig"),
            .target = target,
            .optimize = optimize,
            .link_libc = true,
        }),
    });

    const unit_options = b.addOptions();
    unit_options.addOption(bool, "stress", stress);
    unit_tests.root_module.addOptions("build_options", unit_options);

    const run_unit = b.addRunArtifact(unit_tests);

    const test_step = b.step("test", "Run unit tests");
    test_step.dependOn(&run_unit.step);
    test_step.dependOn(&check_gen.step);

    // --- e2e tests ---
    const e2e_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/e2e.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });

    const e2e_options = b.addOptions();
    e2e_options.addOptionPath("relay_exe", exe.getEmittedBin());
    e2e_tests.root_module.addOptions("build_options", e2e_options);
    e2e_tests.root_module.addImport("relay", lib);

    const run_e2e = b.addRunArtifact(e2e_tests);

    const e2e_step = b.step("e2e", "Run end-to-end tests");
    e2e_step.dependOn(&run_e2e.step);
}
