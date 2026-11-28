// build.zig - Build configuration for ZigKern

const std = @import("std");

pub fn build(b: *std.Build) void {
    // Framework test module (used by `zig test src/tests/framework_test_suite.zig`)
    const test_target = b.resolveTargetQuery(.{
        .cpu_arch = .x86_64,
        .os_tag = .linux,
    });

    const test_module = b.createModule(.{
        .root_source_file = b.path("src/tests/framework_test_suite.zig"),
        .target = test_target,
        .optimize = .Debug,
    });
    test_module.addImport("working_syscalls", b.createModule(.{
        .root_source_file = b.path("src/modules/working_syscalls.zig"),
        .target = test_target,
        .optimize = .Debug,
    }));
    test_module.addImport("elf_loader", b.createModule(.{
        .root_source_file = b.path("src/modules/elf_loader_implementation.zig"),
        .target = test_target,
        .optimize = .Debug,
    }));
    test_module.addImport("universal_syscalls", b.createModule(.{
        .root_source_file = b.path("src/modules/universal_syscalls.zig"),
        .target = test_target,
        .optimize = .Debug,
    }));
    test_module.addImport("syscall_plugins", b.createModule(.{
        .root_source_file = b.path("src/modules/syscall_plugin_system.zig"),
        .target = test_target,
        .optimize = .Debug,
    }));
    test_module.addImport("web_app_profiles", b.createModule(.{
        .root_source_file = b.path("src/modules/web_app_profiles.zig"),
        .target = test_target,
        .optimize = .Debug,
    }));

    const test_step = b.step("test", "Run ZigKern framework tests");
    const framework_tests = b.addTest(.{ .root_module = test_module });
    const run_tests = b.addRunArtifact(framework_tests);
    test_step.dependOn(&run_tests.step);

    // Kernel executable
    const kernel_target = b.resolveTargetQuery(.{
        .cpu_arch = .x86_64,
        .os_tag = .freestanding,
        .abi = .none,
    });

    const config_module = b.addOptions();
    config_module.addOption(u32, "api_revision", 0); // Use API revision 0 for now
    config_module.addOption(bool, "allow_deprecated", false);
    config_module.addOption(bool, "no_pointers", false);

    const limine_module = b.createModule(.{
        .root_source_file = b.path("src/kernel/limine.zig"),
    });
    limine_module.addImport("config", config_module.createModule());

    const kernel_freestanding_module = b.createModule(.{
        .root_source_file = b.path("src/kernel/start.zig"),
        .target = kernel_target,
        .optimize = .Debug,
    });
    kernel_freestanding_module.addImport("limine", limine_module);
    kernel_freestanding_module.addImport("config", config_module.createModule());


    const kernel_freestanding = b.addExecutable(.{
        .name = "kernel_freestanding",
        .root_module = kernel_freestanding_module,
    });
    
    kernel_freestanding.setLinkerScript(b.path("simple_linker_64_pvh.ld"));

    // Install freestanding kernel to zig-out/bin
    const install_kernel_freestanding = b.addInstallArtifact(kernel_freestanding, .{
        .dest_dir = .{ .override = .{ .custom = "bin" } },
    });

    // Add build step for freestanding kernel
    const freestanding_step = b.step("kernel-freestanding", "Build freestanding kernel");
    freestanding_step.dependOn(&install_kernel_freestanding.step);

    // Multiboot kernel
    const kernel_multiboot_module = b.createModule(.{
        .root_source_file = b.path("src/kernel/multiboot_start.zig"),
        .target = kernel_target,
        .optimize = .Debug,
    });

    const kernel_multiboot = b.addExecutable(.{
        .name = "kernel_multiboot",
        .root_module = kernel_multiboot_module,
    });

    kernel_multiboot.setLinkerScript(b.path("simple_linker_64_pvh.ld"));

    // Install multiboot kernel to zig-out/bin
    const install_kernel_multiboot = b.addInstallArtifact(kernel_multiboot, .{
        .dest_dir = .{ .override = .{ .custom = "bin" } },
    });
    b.getInstallStep().dependOn(&install_kernel_multiboot.step);

    // Add build step for multiboot kernel
    const multiboot_step = b.step("kernel-multiboot", "Build multiboot kernel");
    multiboot_step.dependOn(&install_kernel_multiboot.step);

    // Create modules system module
    const modules_module = b.createModule(.{
        .root_source_file = b.path("src/modules/mod.zig"),
    });

    const memory_module = b.createModule(.{
        .root_source_file = b.path("src/modules/memory.zig"),
    });
    memory_module.addImport("mod", modules_module);

    const syscalls_module = b.createModule(.{
        .root_source_file = b.path("src/modules/syscalls.zig"),
    });
    syscalls_module.addImport("mod", modules_module);
    syscalls_module.addImport("memory", memory_module);

    // Modular Redis kernel (currently disabled — see note below)
    //
    // NOTE: kernel-modular is temporarily disabled. It imports src/modules/syscalls.zig
    // which relies on std features (HashMap, page_allocator, log, process args) that are
    // not available in x86_64-freestanding-none on Zig 0.16. A port is tracked as a
    // follow-up after the primary kernel-universal target is healthy.
    //
    // const kernel_modular_module = b.createModule(.{
    //     .root_source_file = b.path("src/kernel/modular_redis_kernel.zig"),
    //     .target = kernel_target,
    //     .optimize = .Debug,
    // });
    // kernel_modular_module.addImport("limine", limine_module);
    // kernel_modular_module.addImport("config", config_module.createModule());
    // kernel_modular_module.addImport("modules", modules_module);
    // kernel_modular_module.addImport("memory", memory_module);
    // kernel_modular_module.addImport("syscalls", syscalls_module);
    //
    // const kernel_modular = b.addExecutable(.{
    //     .name = "kernel_modular_redis",
    //     .root_module = kernel_modular_module,
    // });
    // kernel_modular.setLinkerScript(b.path("simple_linker_64_pvh.ld"));
    //
    // const install_kernel_modular = b.addInstallArtifact(kernel_modular, .{
    //     .dest_dir = .{ .override = .{ .custom = "bin" } },
    // });
    //
    // const modular_step = b.step("kernel-modular", "Build modular Redis-optimized kernel");
    // modular_step.dependOn(&install_kernel_modular.step);

    // Simple modular Redis kernel (working version)
    const kernel_simple_module = b.createModule(.{
        .root_source_file = b.path("src/kernel/simple_modular_kernel.zig"),
        .target = kernel_target,
        .optimize = .Debug,
    });
    kernel_simple_module.addImport("limine", limine_module);

    const kernel_simple = b.addExecutable(.{
        .name = "kernel_simple_modular",
        .root_module = kernel_simple_module,
    });

    kernel_simple.setLinkerScript(b.path("simple_linker_64_pvh.ld"));

    // Install simple modular kernel to zig-out/bin
    const install_kernel_simple = b.addInstallArtifact(kernel_simple, .{
        .dest_dir = .{ .override = .{ .custom = "bin" } },
    });

    // Add build step for simple modular kernel
    const simple_step = b.step("kernel-simple", "Build simple modular Redis kernel (working version)");
    simple_step.dependOn(&install_kernel_simple.step);

    // Universal Binary Loader module
    const universal_loader_module = b.createModule(.{
        .root_source_file = b.path("src/modules/universal_binary_loader.zig"),
    });
    universal_loader_module.addImport("mod", modules_module);
    universal_loader_module.addImport("memory", memory_module);

    // Redis integrated kernel (production demonstration)
    const kernel_redis_module = b.createModule(.{
        .root_source_file = b.path("src/kernel/redis_integrated_kernel.zig"),
        .target = kernel_target,
        .optimize = .Debug,
    });
    kernel_redis_module.addImport("limine", limine_module);

    const kernel_redis = b.addExecutable(.{
        .name = "kernel_redis_integrated",
        .root_module = kernel_redis_module,
    });

    kernel_redis.setLinkerScript(b.path("simple_linker_64_pvh.ld"));

    // Install Redis integrated kernel to zig-out/bin
    const install_kernel_redis = b.addInstallArtifact(kernel_redis, .{
        .dest_dir = .{ .override = .{ .custom = "bin" } },
    });

    // Add build step for Redis integrated kernel
    const redis_step = b.step("kernel-redis", "Build Redis integrated kernel (production demo)");
    redis_step.dependOn(&install_kernel_redis.step);

    // Universal Binary Framework (main framework)
    const kernel_universal_module = b.createModule(.{
        .root_source_file = b.path("src/kernel/universal_unikernel.zig"),
        .target = kernel_target,
        .optimize = .Debug,
    });
    kernel_universal_module.addImport("limine", limine_module);
    kernel_universal_module.addImport("modules", modules_module);
    kernel_universal_module.addImport("memory", memory_module);
    kernel_universal_module.addImport("universal_loader", universal_loader_module);

    const kernel_universal = b.addExecutable(.{
        .name = "kernel_universal_framework",
        .root_module = kernel_universal_module,
    });

    kernel_universal.setLinkerScript(b.path("simple_linker_64_pvh.ld"));

    // Install universal framework kernel to zig-out/bin
    const install_kernel_universal = b.addInstallArtifact(kernel_universal, .{
        .dest_dir = .{ .override = .{ .custom = "bin" } },
    });

    // Add build step for universal framework kernel
    const universal_step = b.step("kernel-universal", "Build universal binary framework kernel");
    universal_step.dependOn(&install_kernel_universal.step);


    // Proxy server
    const proxy_target = b.resolveTargetQuery(.{
        .cpu_arch = .x86_64,
        .os_tag = .linux,
    });
    const proxy_module = b.createModule(.{
        .root_source_file = b.path("src/proxy/proxy.zig"),
        .target = proxy_target,
        .optimize = .Debug,
    });
    const proxy_exe = b.addExecutable(.{
        .name = "proxy",
        .root_module = proxy_module,
    });
    
    // Install proxy to zig-out/bin
    const install_proxy = b.addInstallArtifact(proxy_exe, .{
        .dest_dir = .{ .override = .{ .custom = "bin" } },
    });
    b.getInstallStep().dependOn(&install_proxy.step);

    // Add build step for proxy server
    const proxy_step = b.step("proxy", "Build proxy server");
    proxy_step.dependOn(&install_proxy.step);
}
