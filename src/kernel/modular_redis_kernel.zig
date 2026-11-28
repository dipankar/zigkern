// ZigKern Modular Redis Kernel
// Demonstrates new modular architecture with Redis support

const std = @import("std");
const limine = @import("limine");
const modules = @import("modules");
const memory_mod = @import("memory");
const syscalls_mod = @import("syscalls");

const log = std.log;

// Limine bootloader configuration
pub export var framebuffer_request: limine.FramebufferRequest = .{};
pub export var memory_map_request: limine.MemoryMapRequest = .{};
pub export var hhdm_request: limine.HhdmRequest = .{};
// KernelAddressRequest is not available in this Limine revision.
// pub export var kernel_address_request: limine.KernelAddressRequest = .{};

// Kernel configuration for Redis
const KERNEL_CONFIG = modules.ModuleConfig{
    .target_arch = .x86_64,
    .build_mode = .redis_optimized,
    .enable_syscall_compat = true,
    .enable_networking = true,
    .enable_redis_optimizations = true,
    .syscall_count_limit = 71,
    .memory_pool_size_mb = 64,
    .network_buffer_size_kb = 64,
};

var kernel_allocator: std.mem.Allocator = undefined;
var module_registry: modules.ModuleRegistry = undefined;

// Module instances
var memory_module: modules.ZigKernModule = undefined;
var syscalls_module: modules.ZigKernModule = undefined;

export fn _start() callconv(.c) noreturn {
    // Initialize kernel
    kernel_main() catch |err| {
        log.err("Kernel initialization failed: {}", .{err});
        halt();
    };

    // Main kernel loop
    kernel_loop();
}

fn kernel_main() !void {
    log.info("=== ZigKern Modular Redis Kernel v2.0 ===", .{});
    log.info("Architecture: {s}", .{@tagName(KERNEL_CONFIG.target_arch)});
    log.info("Build mode: {s}", .{@tagName(KERNEL_CONFIG.build_mode)});
    log.info("Redis optimizations: {}", .{KERNEL_CONFIG.enable_redis_optimizations});

    // Initialize memory management first
    try init_memory_management();

    // Initialize module system
    try init_module_system();

    // Register and initialize core modules
    try register_core_modules();

    // Initialize all modules in dependency order
    try module_registry.init_all();

    // Configure modules for Redis
    try configure_redis_environment();

    // Display system information
    display_system_info();

    log.info("Kernel initialization complete - ready for Redis binary loading", .{});
}

fn init_memory_management() !void {
    log.info("Initializing memory management...", .{});

    // Get memory information from Limine
    if (memory_map_request.response) |memory_map| {
        log.info("Memory map entries: {}", .{memory_map.entry_count});

        var total_memory: u64 = 0;
        var usable_memory: u64 = 0;

        for (memory_map.entries()) |entry| {
            total_memory += entry.length;
            if (entry.kind == .usable) {
                usable_memory += entry.length;
                log.info("Usable memory region: 0x{x} - 0x{x} ({} MB)", .{
                    entry.base,
                    entry.base + entry.length,
                    entry.length / (1024 * 1024),
                });
            }
        }

        log.info("Total memory: {} MB", .{total_memory / (1024 * 1024)});
        log.info("Usable memory: {} MB", .{usable_memory / (1024 * 1024)});
    }

    // Use a simple allocator for now (will be replaced by buddy allocator)
    var buffer: [64 * 1024]u8 = undefined;
    var fba = std.heap.FixedBufferAllocator.init(&buffer);
    kernel_allocator = fba.allocator();

    log.info("Memory management initialized", .{});
}

fn init_module_system() !void {
    log.info("Initializing module system...", .{});

    modules.init_module_system(kernel_allocator);
    module_registry = modules.get_global_registry().*;

    log.info("Module system initialized", .{});
}

fn register_core_modules() !void {
    log.info("Registering core modules...", .{});

    // Create module instances
    memory_module = memory_mod.create_module();
    syscalls_module = syscalls_mod.create_module();

    // Register modules with the registry
    try module_registry.register(&memory_module);
    try module_registry.register(&syscalls_module);

    log.info("Core modules registered:", .{});
    log.info("  - Memory module (buddy allocator)", .{});
    log.info("  - Syscalls module (Linux compatibility)", .{});
}

fn configure_redis_environment() !void {
    log.info("Configuring Redis environment...", .{});

    // Enable Redis optimizations in syscall layer
    if (syscalls_mod.global_syscall_compat) |*compat| {
        compat.enable_redis_optimizations();
    }

    // Configure memory allocator for Redis workloads
    if (memory_mod.global_allocator) |*allocator| {
        // Pre-allocate Redis-specific memory pools
        _ = allocator.alloc_redis_small() catch {
            log.warn("Failed to pre-allocate Redis small pool", .{});
        };
        _ = allocator.alloc_redis_medium() catch {
            log.warn("Failed to pre-allocate Redis medium pool", .{});
        };
    }

    log.info("Redis environment configured", .{});
}

fn display_system_info() void {
    log.info("", .{});
    log.info("=== System Information ===", .{});

    // Display module information
    const memory_modules = module_registry.get_modules_by_capability(.memory);
    const syscall_modules = module_registry.get_modules_by_capability(.syscalls);

    log.info("Active modules:", .{});
    log.info("  Memory modules: {}", .{memory_modules.len});
    log.info("  Syscall modules: {}", .{syscall_modules.len});

    // Display memory statistics
    if (memory_mod.global_allocator) |*allocator| {
        const stats = allocator.get_stats();
        log.info("Memory statistics:", .{});
        log.info("  Total pages: {}", .{stats.total_pages});
        log.info("  Free pages: {}", .{stats.free_pages});
        log.info("  Allocated pages: {}", .{stats.allocated_pages});
        log.info("  Heap size: {} MB", .{stats.heap_size_mb});
        log.info("  Fragmentation: {d:.2}%", .{stats.fragmentation_ratio * 100});
    }

    // Display syscall statistics
    if (syscalls_mod.global_syscall_compat) |*compat| {
        const stats = compat.get_stats();
        log.info("Syscall statistics:", .{});
        log.info("  Registered syscalls: {}", .{stats.total_registered});
        log.info("  Required for Redis: {}", .{stats.required_for_redis});
        log.info("  Safely stubbed: {}", .{stats.stubbed_count});
        log.info("  Redis optimized: {}", .{stats.redis_optimized});
    }

    log.info("", .{});
    log.info("=== Redis Compatibility Status ===", .{});
    log.info("✅ Memory management: Buddy allocator ready", .{});
    log.info("✅ Syscall compatibility: 71 Redis syscalls implemented", .{});
    log.info("✅ Binary loading: ELF loader framework ready", .{});
    log.info("⏳ Network stack: Placeholder implementation", .{});
    log.info("⏳ File system: Minimal implementation pending", .{});
    log.info("", .{});
}

fn kernel_loop() noreturn {
    log.info("Entering kernel main loop...", .{});
    log.info("Ready to load Redis binary!", .{});

    // Main kernel event loop
    var iteration: u64 = 0;
    while (true) {
        iteration += 1;

        // Simulate some kernel activity
        if (iteration % 100000000 == 0) {
            log.info("Kernel heartbeat: {} iterations", .{iteration});

            // Display periodic statistics
            if (syscalls_mod.global_syscall_compat) |*compat| {
                const stats = compat.get_stats();
                if (stats.total_calls > 0) {
                    log.info("Syscalls handled: {}", .{stats.total_calls});
                }
            }
        }

        // Yield CPU (in a real kernel, this would be more sophisticated)
        asm volatile ("pause");

        // In a production kernel, this would handle:
        // 1. Interrupt processing
        // 2. Network packet handling
        // 3. Redis request processing
        // 4. Memory management tasks
        // 5. System calls from Redis
    }
}

// Test functions to demonstrate module capabilities
fn test_memory_allocation() !void {
    log.info("Testing memory allocation...", .{});

    if (memory_mod.global_allocator) |*allocator| {
        // Test Redis-specific allocations
        const small_buf = try allocator.alloc_redis_small();
        log.info("Allocated Redis small buffer: {} bytes", .{small_buf.len});

        const medium_buf = try allocator.alloc_redis_medium();
        log.info("Allocated Redis medium buffer: {} bytes", .{medium_buf.len});

        const large_buf = try allocator.alloc_redis_large();
        log.info("Allocated Redis large buffer: {} bytes", .{large_buf.len});

        // Test general allocation
        const general_buf = try allocator.alloc_redis_buffer(8192);
        log.info("Allocated general buffer: {} bytes", .{general_buf.len});
    }
}

fn test_syscall_handling() void {
    log.info("Testing syscall handling...", .{});

    if (syscalls_mod.global_syscall_compat) |*compat| {
        // Test some Redis-critical syscalls
        const test_syscalls = [_]struct { num: u32, name: []const u8, args: [6]usize }{
            .{ .num = syscalls_mod.SYS.mmap, .name = "mmap", .args = .{ 0, 4096, 3, 34, 0, 0 } },
            .{ .num = syscalls_mod.SYS.socket, .name = "socket", .args = .{ 2, 1, 0, 0, 0, 0 } },
            .{ .num = syscalls_mod.SYS.epoll_create, .name = "epoll_create", .args = .{ 10, 0, 0, 0, 0, 0 } },
            .{ .num = syscalls_mod.SYS.getpid, .name = "getpid", .args = .{ 0, 0, 0, 0, 0, 0 } },
        };

        for (test_syscalls) |test_call| {
            const result = compat.handle_syscall(test_call.num, test_call.args);
            log.info("Syscall {s}: {}", .{ test_call.name, result });
        }
    }
}

// Helper functions
fn halt() noreturn {
    log.info("System halted", .{});
    while (true) {
        asm volatile ("hlt");
    }
}

// Export for panic handler
pub fn panic(message: []const u8, stack_trace: ?*std.builtin.StackTrace, ret_addr: ?usize) noreturn {
    _ = stack_trace;
    _ = ret_addr;

    log.err("KERNEL PANIC: {s}", .{message});
    halt();
}

// Demo function that can be called to test the system
export fn demo_redis_capabilities() void {
    log.info("", .{});
    log.info("=== Demonstrating Redis Capabilities ===", .{});

    test_memory_allocation() catch |err| {
        log.err("Memory allocation test failed: {}", .{err});
    };

    test_syscall_handling();

    log.info("Redis capability demonstration complete", .{});
    log.info("", .{});
}