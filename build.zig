// build.zig - Build configuration for ZigKern

const std = @import("std");

pub fn build(b: *std.Build) void {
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
    
    kernel_freestanding.setLinkerScript(b.path("linker.ld"));
    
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

    kernel_multiboot.setLinkerScript(b.path("linker.ld"));

    // Install multiboot kernel to zig-out/bin
    const install_kernel_multiboot = b.addInstallArtifact(kernel_multiboot, .{
        .dest_dir = .{ .override = .{ .custom = "bin" } },
    });
    b.getInstallStep().dependOn(&install_kernel_multiboot.step);

    // Add build step for multiboot kernel
    const multiboot_step = b.step("kernel-multiboot", "Build multiboot kernel");
    multiboot_step.dependOn(&install_kernel_multiboot.step);


    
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
}
