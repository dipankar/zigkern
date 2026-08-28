// ZigKern Framework Test Suite
// Comprehensive tests for the universal binary execution framework

const std = @import("std");
const testing = std.testing;
const working_syscalls = @import("../modules/working_syscalls.zig");
const elf_loader = @import("../modules/elf_loader_implementation.zig");
const universal_syscalls = @import("../modules/universal_syscalls.zig");
const syscall_plugins = @import("../modules/syscall_plugin_system.zig");
const web_app_profiles = @import("../modules/web_app_profiles.zig");

// Test result structure
const TestResult = struct {
    name: []const u8,
    passed: bool,
    error_message: ?[]const u8,
    execution_time_ns: u64,
};

// Test suite runner
pub const FrameworkTestSuite = struct {
    allocator: std.mem.Allocator,
    results: std.ArrayList(TestResult),

    pub fn init(allocator: std.mem.Allocator) FrameworkTestSuite {
        return FrameworkTestSuite{
            .allocator = allocator,
            .results = std.ArrayList(TestResult).init(allocator),
        };
    }

    pub fn deinit(self: *FrameworkTestSuite) void {
        self.results.deinit();
    }

    pub fn run_all_tests(self: *FrameworkTestSuite) !void {
        std.log.info("🧪 Starting ZigKern Framework Test Suite");
        std.log.info("=========================================");

        // Core syscall tests
        try self.run_test("Basic Syscall Operations", test_basic_syscalls);
        try self.run_test("File Operations", test_file_operations);
        try self.run_test("Network Operations", test_network_operations);
        try self.run_test("Memory Management", test_memory_management);

        // ELF loader tests
        try self.run_test("ELF Header Parsing", test_elf_header_parsing);
        try self.run_test("ELF Binary Loading", test_elf_binary_loading);
        try self.run_test("Binary Execution Simulation", test_binary_execution);

        // Plugin system tests
        try self.run_test("Plugin Registry", test_plugin_registry);
        try self.run_test("Plugin Configuration", test_plugin_configuration);
        try self.run_test("Syscall Plugin Loading", test_syscall_plugin_loading);

        // Web application tests
        try self.run_test("Web Framework Detection", test_web_framework_detection);
        try self.run_test("Application Profile Loading", test_application_profiles);
        try self.run_test("Multi-Language Support", test_multi_language_support);

        // Integration tests
        try self.run_test("End-to-End Binary Deployment", test_e2e_deployment);
        try self.run_test("Performance Characteristics", test_performance);

        // Print test summary
        self.print_test_summary();
    }

    fn run_test(self: *FrameworkTestSuite, test_name: []const u8, test_func: fn() anyerror!void) !void {
        const start_time = std.time.nanoTimestamp();

        std.log.info("🔬 Running: {s}", .{test_name});

        var result = TestResult{
            .name = test_name,
            .passed = false,
            .error_message = null,
            .execution_time_ns = 0,
        };

        test_func() catch |err| {
            result.error_message = @errorName(err);
            result.execution_time_ns = @intCast(std.time.nanoTimestamp() - start_time);
            try self.results.append(result);
            std.log.err("   ❌ FAILED: {s}", .{@errorName(err)});
            return;
        };

        result.passed = true;
        result.execution_time_ns = @intCast(std.time.nanoTimestamp() - start_time);
        try self.results.append(result);
        std.log.info("   ✅ PASSED ({d:.2}ms)", .{@as(f64, @floatFromInt(result.execution_time_ns)) / 1_000_000.0});
    }

    fn print_test_summary(self: *FrameworkTestSuite) void {
        var passed: u32 = 0;
        var failed: u32 = 0;
        var total_time_ns: u64 = 0;

        std.log.info("");
        std.log.info("📊 Test Summary");
        std.log.info("===============");

        for (self.results.items) |result| {
            if (result.passed) {
                passed += 1;
                std.log.info("✅ {s}: PASSED ({d:.2}ms)", .{ result.name, @as(f64, @floatFromInt(result.execution_time_ns)) / 1_000_000.0 });
            } else {
                failed += 1;
                const error_msg = result.error_message orelse "Unknown error";
                std.log.info("❌ {s}: FAILED - {s}", .{ result.name, error_msg });
            }
            total_time_ns += result.execution_time_ns;
        }

        std.log.info("");
        std.log.info("Results: {}/{} tests passed ({d:.1}%)", .{ passed, passed + failed, @as(f64, @floatFromInt(passed)) / @as(f64, @floatFromInt(passed + failed)) * 100.0 });
        std.log.info("Total execution time: {d:.2}ms", .{@as(f64, @floatFromInt(total_time_ns)) / 1_000_000.0});

        if (failed == 0) {
            std.log.info("🎉 All tests passed!");
        } else {
            std.log.info("⚠️  {} test(s) failed", .{failed});
        }
    }
};

// Individual test functions

fn test_basic_syscalls() !void {
    working_syscalls.init_syscall_state();

    // Test write to stdout
    const test_data = "Test output";
    const write_result = working_syscalls.sys_write_working([_]usize{ 1, @intFromPtr(test_data.ptr), test_data.len, 0, 0, 0 });
    try testing.expect(write_result == .success);
    try testing.expect(write_result.success == test_data.len);

    // Test exit syscall
    const exit_result = working_syscalls.sys_exit_working([_]usize{ 0, 0, 0, 0, 0, 0 });
    try testing.expect(exit_result == .success);
}

fn test_file_operations() !void {
    working_syscalls.init_syscall_state();

    // Test open
    const file_path = "/tmp/test.txt";
    const open_result = working_syscalls.sys_open_working([_]usize{ @intFromPtr(file_path.ptr), 0, 0, 0, 0, 0 });
    try testing.expect(open_result == .success);
    const fd = open_result.success;

    // Test write
    const test_data = "Hello, ZigKern!";
    const write_result = working_syscalls.sys_write_working([_]usize{ fd, @intFromPtr(test_data.ptr), test_data.len, 0, 0, 0 });
    try testing.expect(write_result == .success);
    try testing.expect(write_result.success == test_data.len);

    // Test read (reset file offset first by reopening)
    var buffer: [100]u8 = undefined;
    const read_result = working_syscalls.sys_read_working([_]usize{ fd, @intFromPtr(&buffer), buffer.len, 0, 0, 0 });
    try testing.expect(read_result == .success);

    // Test close
    const close_result = working_syscalls.sys_close_working([_]usize{ fd, 0, 0, 0, 0, 0 });
    try testing.expect(close_result == .success);
}

fn test_network_operations() !void {
    working_syscalls.init_syscall_state();

    // Test socket creation
    const socket_result = working_syscalls.sys_socket_working([_]usize{ 2, 1, 0, 0, 0, 0 }); // AF_INET, SOCK_STREAM
    try testing.expect(socket_result == .success);
    const socket_fd = socket_result.success;

    // Test bind
    const bind_result = working_syscalls.sys_bind_working([_]usize{ socket_fd, 0, 0, 0, 0, 0 });
    try testing.expect(bind_result == .success);

    // Test listen
    const listen_result = working_syscalls.sys_listen_working([_]usize{ socket_fd, 10, 0, 0, 0, 0 });
    try testing.expect(listen_result == .success);

    // Test accept (simulated)
    const accept_result = working_syscalls.sys_accept_working([_]usize{ socket_fd, 0, 0, 0, 0, 0 });
    try testing.expect(accept_result == .success);
}

fn test_memory_management() !void {
    working_syscalls.init_syscall_state();

    // Test mmap
    const mmap_result = working_syscalls.sys_mmap_working([_]usize{ 0, 4096, 3, 1, -1, 0 });
    try testing.expect(mmap_result == .success);
    const addr = mmap_result.success;

    // Test that address is reasonable
    try testing.expect(addr > 0);

    // Test munmap
    const munmap_result = working_syscalls.sys_munmap_working([_]usize{ addr, 4096, 0, 0, 0, 0 });
    try testing.expect(munmap_result == .success);

    // Test brk
    const brk_result = working_syscalls.sys_brk_working([_]usize{ 0, 0, 0, 0, 0, 0 });
    try testing.expect(brk_result == .success);
}

fn test_elf_header_parsing() !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    // Create test ELF binary
    const test_binary = try elf_loader.create_test_elf_binary(allocator);
    defer allocator.free(test_binary);

    var elf_loader_instance = elf_loader.ElfLoader.init(allocator);

    // Test header parsing
    const elf_header = try elf_loader_instance.parse_elf_header(test_binary);

    // Validate parsed header
    try testing.expect(elf_header.e_ident[0] == 0x7f);
    try testing.expect(elf_header.e_ident[1] == 'E');
    try testing.expect(elf_header.e_ident[2] == 'L');
    try testing.expect(elf_header.e_ident[3] == 'F');
    try testing.expect(elf_header.e_machine == 62); // EM_X86_64
}

fn test_elf_binary_loading() !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    // Create test ELF binary
    const test_binary = try elf_loader.create_test_elf_binary(allocator);
    defer allocator.free(test_binary);

    var elf_loader_instance = elf_loader.ElfLoader.init(allocator);

    // Test loading
    var loaded_binary = try elf_loader_instance.load_binary(test_binary);
    defer loaded_binary.deinit();

    // Validate loaded binary
    try testing.expect(loaded_binary.entry_point == 0x401000);
    try testing.expect(loaded_binary.segments.len > 0);
    try testing.expect(loaded_binary.binary_type == .executable);
}

fn test_binary_execution() !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    // Create and load test binary
    const test_binary = try elf_loader.create_test_elf_binary(allocator);
    defer allocator.free(test_binary);

    var elf_loader_instance = elf_loader.ElfLoader.init(allocator);
    var loaded_binary = try elf_loader_instance.load_binary(test_binary);
    defer loaded_binary.deinit();

    // Test execution (simulation)
    try elf_loader_instance.execute_binary(&loaded_binary);
}

fn test_plugin_registry() !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    var registry = try syscall_plugins.SyscallPluginRegistry.init(allocator);
    defer registry.deinit();

    // Test that built-in plugins are registered
    try testing.expect(registry.plugins.items.len > 0);
}

fn test_plugin_configuration() !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    var registry = try syscall_plugins.SyscallPluginRegistry.init(allocator);
    defer registry.deinit();

    // Test enabling a plugin
    try registry.enable_plugin("core_io");

    // Verify plugin is enabled
    try testing.expect(registry.enabled_plugins.get("core_io") == true);
}

fn test_syscall_plugin_loading() !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    var registry = try syscall_plugins.SyscallPluginRegistry.init(allocator);
    defer registry.deinit();

    // Test application-specific plugin loading
    try registry.enable_plugins_for_application(.stateless_web_python);

    // Verify required plugins are enabled
    try testing.expect(registry.enabled_plugins.get("core_io") == true);
    try testing.expect(registry.enabled_plugins.get("memory") == true);
    try testing.expect(registry.enabled_plugins.get("basic_network") == true);
}

fn test_web_framework_detection() !void {
    // Test framework detection from binary names
    try testing.expect(web_app_profiles.detect_web_framework("flask-app") == .flask);
    try testing.expect(web_app_profiles.detect_web_framework("my-express-server") == .express);
    try testing.expect(web_app_profiles.detect_web_framework("spring-boot-app.jar") == .spring_boot);
    try testing.expect(web_app_profiles.detect_web_framework("gin-api") == .gin);
    try testing.expect(web_app_profiles.detect_web_framework("unknown-app") == null);
}

fn test_application_profiles() !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    var manager = try web_app_profiles.WebAppDeploymentManager.init(allocator);
    defer manager.deinit();

    // Test profile retrieval
    const flask_profile = manager.get_profile(.flask);
    try testing.expect(flask_profile != null);
    try testing.expect(flask_profile.?.memory_mb == 32);
    try testing.expect(flask_profile.?.cold_start_time_ms == 50);

    const fastapi_profile = manager.get_profile(.fastapi);
    try testing.expect(fastapi_profile != null);
    try testing.expect(fastapi_profile.?.memory_mb == 48);
}

fn test_multi_language_support() !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    var manager = try web_app_profiles.WebAppDeploymentManager.init(allocator);
    defer manager.deinit();

    // Test different language frameworks
    const languages = [_]web_app_profiles.WebFramework{ .flask, .sinatra, .spring_boot, .express, .gin, .actix_web };

    for (languages) |framework| {
        const profile = manager.get_profile(framework);
        try testing.expect(profile != null);
        try testing.expect(profile.?.memory_mb > 0);
        try testing.expect(profile.?.required_plugins.len > 0);
    }
}

fn test_e2e_deployment() !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    // Initialize all components
    working_syscalls.init_syscall_state();

    var plugin_registry = try syscall_plugins.SyscallPluginRegistry.init(allocator);
    defer plugin_registry.deinit();

    var web_manager = try web_app_profiles.WebAppDeploymentManager.init(allocator);
    defer web_manager.deinit();

    var elf_loader_instance = elf_loader.ElfLoader.init(allocator);

    // Simulate Flask application deployment
    try web_manager.configure_for_web_app(.flask, &plugin_registry);

    // Create and load a test binary
    const test_binary = try elf_loader.create_test_elf_binary(allocator);
    defer allocator.free(test_binary);

    var loaded_binary = try elf_loader_instance.load_binary(test_binary);
    defer loaded_binary.deinit();

    // Simulate execution
    try elf_loader_instance.execute_binary(&loaded_binary);

    // Verify deployment stats
    const stats = web_manager.get_deployment_stats();
    try testing.expect(stats.total_frameworks > 0);
    try testing.expect(stats.supported_languages > 0);
}

fn test_performance() !void {
    const iterations = 1000;

    // Benchmark syscall performance
    const start_time = std.time.nanoTimestamp();

    working_syscalls.init_syscall_state();

    for (0..iterations) |_| {
        const test_data = "benchmark";
        _ = working_syscalls.sys_write_working([_]usize{ 1, @intFromPtr(test_data.ptr), test_data.len, 0, 0, 0 });
    }

    const end_time = std.time.nanoTimestamp();
    const total_time_ns = end_time - start_time;
    const avg_time_ns = total_time_ns / iterations;

    std.log.info("Syscall performance: {d:.2}ns per call", .{@as(f64, @floatFromInt(avg_time_ns))});

    // Verify performance is reasonable (less than 1000ns per syscall)
    try testing.expect(avg_time_ns < 1000);
}

// Main test runner
pub fn main() !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    var test_suite = FrameworkTestSuite.init(allocator);
    defer test_suite.deinit();

    try test_suite.run_all_tests();
}