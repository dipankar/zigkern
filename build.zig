// build.zig - Build configuration for ZigKern

const std = @import("std");

pub fn build(b: *std.Build) void {
    // Kernel executable
    const kernel_target = b.resolveTargetQuery(.{
        .cpu_arch = .x86_64,
        .os_tag = .freestanding,
        .abi = .none,
    });
    const kernel_module = b.createModule(.{
        .root_source_file = b.path("src/kernel/start.zig"),
        .target = kernel_target,
        .optimize = .Debug,
    });
    const kernel_exe = b.addExecutable(.{
        .name = "kernel",
        .root_module = kernel_module,
    });
    
    // Set linker script
    kernel_exe.setLinkerScript(b.path("linker.ld"));
    
    // Install kernel to zig-out/bin
    const install_kernel = b.addInstallArtifact(kernel_exe, .{
        .dest_dir = .{ .override = .{ .custom = "bin" } },
    });
    b.getInstallStep().dependOn(&install_kernel.step);
    
    // Freestanding kernel (same as kernel but with different name)
    const kernel_freestanding_target = b.resolveTargetQuery(.{
        .cpu_arch = .x86_64,
        .os_tag = .freestanding,
        .abi = .none,
    });
    const kernel_freestanding_module = b.createModule(.{
        .root_source_file = b.path("src/kernel/start.zig"),
        .target = kernel_freestanding_target,
        .optimize = .Debug,
    });
    const kernel_freestanding = b.addExecutable(.{
        .name = "kernel_freestanding",
        .root_module = kernel_freestanding_module,
    });
    
    kernel_freestanding.setLinkerScript(b.path("linker.ld"));
    
    // Install freestanding kernel to zig-out/bin
    const install_kernel_freestanding = b.addInstallArtifact(kernel_freestanding, .{
        .dest_dir = .{ .override = .{ .custom = "bin" } },
    });
    b.getInstallStep().dependOn(&install_kernel_freestanding.step);
    
    // Add build step for freestanding kernel
    const freestanding_step = b.step("kernel-freestanding", "Build freestanding kernel");
    freestanding_step.dependOn(&install_kernel_freestanding.step);
    
    
    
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
