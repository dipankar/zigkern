// proxy_build.zig - Build configuration for the proxy server

const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    // Create the proxy server executable
    const proxy = b.addExecutable(.{
        .name = "proxy",
        .root_source_file = b.path("src/proxy/proxy.zig"),
        .target = target,
        .optimize = optimize,
    });
    b.installArtifact(proxy);
    
    // Add run step for the proxy server
    const run_cmd = b.addRunArtifact(proxy);
    run_cmd.step.dependOn(&b.install_step);
    if (b.args) |args| {
        run_cmd.addArgs(args);
    }
    
    const run_step = b.step("run-proxy", "Run the proxy server");
    run_step.dependOn(&run_cmd.step);
}