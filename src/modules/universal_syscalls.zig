// ZigKern Universal Syscall Compatibility Layer
// Dynamic syscall layer that adapts to any Linux binary's requirements

const std = @import("std");
const mod = @import("mod");
const memory = @import("memory");
const log = std.log;

pub const SyscallError = error{
    InvalidSyscall,
    NotImplemented,
    PermissionDenied,
    InvalidArgument,
    ResourceUnavailable,
    BinaryNotSupported,
};

pub const SyscallResult = union(enum) {
    success: usize,
    err: i32,
    stub: usize, // For safely stubbed syscalls
};

// Binary Type Categories for syscall optimization
pub const BinaryCategory = enum {
    server_application,     // Redis, Nginx, Apache, etc.
    database_engine,        // SQLite, PostgreSQL, MySQL
    runtime_environment,    // Node.js, Python, JVM
    cli_tool,              // Command line utilities
    general_application,    // Unknown/generic applications
};

// Syscall categories for modular loading
pub const SyscallCategory = enum {
    core_io,               // read, write, open, close
    memory_management,     // mmap, munmap, brk
    networking,            // socket, bind, listen, accept
    filesystem,            // stat, access, mkdir, unlink
    process_management,    // getpid, fork, exec, wait
    time_operations,       // time, gettimeofday, clock_gettime
    signal_handling,       // sigaction, sigprocmask
    event_handling,        // epoll, poll, select
    security,              // setuid, setgid, capabilities
    advanced_io,           // sendfile, splice, tee
    debugging,             // ptrace, perf_event_open
    containers,            // clone, unshare, setns
};

// Universal syscall profile for different binary types
const SyscallProfile = struct {
    binary_category: BinaryCategory,
    required_categories: []const SyscallCategory,
    optional_categories: []const SyscallCategory,
    critical_syscalls: []const u32,
    performance_critical: []const u32,
    can_stub_safely: []const u32,
    memory_requirements: u32, // MB
    expected_fd_count: u32,
    network_enabled: bool,
    filesystem_enabled: bool,
};

// Predefined profiles for common binary types
const UNIVERSAL_PROFILES = struct {
    pub const REDIS_SERVER = SyscallProfile{
        .binary_category = .server_application,
        .required_categories = &[_]SyscallCategory{ .core_io, .memory_management, .networking, .event_handling, .time_operations },
        .optional_categories = &[_]SyscallCategory{ .filesystem, .signal_handling },
        .critical_syscalls = &[_]u32{ 0, 1, 2, 3, 9, 11, 12, 41, 42, 43, 44, 213, 232 }, // read, write, open, close, mmap, munmap, brk, socket, bind, listen, accept, epoll_create, epoll_wait
        .performance_critical = &[_]u32{ 0, 1, 213, 232 }, // read, write, epoll_create, epoll_wait
        .can_stub_safely = &[_]u32{ 39, 102, 104, 105, 107 }, // getpid, getuid, getgid, geteuid, getegid
        .memory_requirements = 64,
        .expected_fd_count = 1000,
        .network_enabled = true,
        .filesystem_enabled = false,
    };

    pub const NGINX_SERVER = SyscallProfile{
        .binary_category = .server_application,
        .required_categories = &[_]SyscallCategory{ .core_io, .memory_management, .networking, .filesystem, .event_handling, .process_management },
        .optional_categories = &[_]SyscallCategory{ .signal_handling, .security },
        .critical_syscalls = &[_]u32{ 0, 1, 2, 3, 4, 9, 11, 21, 41, 42, 43, 44, 213, 232 },
        .performance_critical = &[_]u32{ 0, 1, 40, 213, 232 }, // read, write, sendfile, epoll_create, epoll_wait
        .can_stub_safely = &[_]u32{ 39, 102, 104, 105, 107 },
        .memory_requirements = 32,
        .expected_fd_count = 2000,
        .network_enabled = true,
        .filesystem_enabled = true,
    };

    pub const NODEJS_RUNTIME = SyscallProfile{
        .binary_category = .runtime_environment,
        .required_categories = &[_]SyscallCategory{ .core_io, .memory_management, .networking, .filesystem, .event_handling, .time_operations },
        .optional_categories = &[_]SyscallCategory{ .process_management, .signal_handling, .advanced_io },
        .critical_syscalls = &[_]u32{ 0, 1, 2, 3, 9, 11, 12, 41, 42, 43, 44, 56, 57, 58 },
        .performance_critical = &[_]u32{ 0, 1, 9, 11, 213, 232 },
        .can_stub_safely = &[_]u32{ 39, 102, 104, 105, 107 },
        .memory_requirements = 128,
        .expected_fd_count = 500,
        .network_enabled = true,
        .filesystem_enabled = true,
    };

    pub const SQLITE_DATABASE = SyscallProfile{
        .binary_category = .database_engine,
        .required_categories = &[_]SyscallCategory{ .core_io, .memory_management, .filesystem, .time_operations },
        .optional_categories = &[_]SyscallCategory{ .signal_handling },
        .critical_syscalls = &[_]u32{ 0, 1, 2, 3, 4, 5, 8, 9, 11, 12, 72, 73, 74 }, // file I/O + flock, fsync, fdatasync
        .performance_critical = &[_]u32{ 0, 1, 8, 9, 11 }, // read, write, lseek, mmap, munmap
        .can_stub_safely = &[_]u32{ 39, 102, 104, 105, 107 },
        .memory_requirements = 16,
        .expected_fd_count = 50,
        .network_enabled = false,
        .filesystem_enabled = true,
    };

    pub const PYTHON_INTERPRETER = SyscallProfile{
        .binary_category = .runtime_environment,
        .required_categories = &[_]SyscallCategory{ .core_io, .memory_management, .filesystem, .process_management, .time_operations },
        .optional_categories = &[_]SyscallCategory{ .networking, .signal_handling, .debugging },
        .critical_syscalls = &[_]u32{ 0, 1, 2, 3, 4, 9, 11, 12, 56, 57, 58, 59, 60 },
        .performance_critical = &[_]u32{ 0, 1, 9, 11, 12 },
        .can_stub_safely = &[_]u32{ 39, 102, 104, 105, 107 },
        .memory_requirements = 64,
        .expected_fd_count = 100,
        .network_enabled = true,
        .filesystem_enabled = true,
    };

    pub const CLI_TOOL = SyscallProfile{
        .binary_category = .cli_tool,
        .required_categories = &[_]SyscallCategory{ .core_io, .memory_management },
        .optional_categories = &[_]SyscallCategory{ .filesystem, .process_management },
        .critical_syscalls = &[_]u32{ 0, 1, 2, 3, 9, 11, 12, 60 }, // basic I/O + exit
        .performance_critical = &[_]u32{ 0, 1 },
        .can_stub_safely = &[_]u32{ 39, 102, 104, 105, 107, 97, 98 }, // Most process-related syscalls
        .memory_requirements = 8,
        .expected_fd_count = 10,
        .network_enabled = false,
        .filesystem_enabled = true,
    };

    pub const GENERAL_APPLICATION = SyscallProfile{
        .binary_category = .general_application,
        .required_categories = &[_]SyscallCategory{ .core_io, .memory_management, .filesystem },
        .optional_categories = &[_]SyscallCategory{ .networking, .process_management, .time_operations, .signal_handling },
        .critical_syscalls = &[_]u32{ 0, 1, 2, 3, 9, 11, 12, 60 },
        .performance_critical = &[_]u32{ 0, 1, 9, 11 },
        .can_stub_safely = &[_]u32{ 39, 102, 104, 105, 107 },
        .memory_requirements = 32,
        .expected_fd_count = 100,
        .network_enabled = true,
        .filesystem_enabled = true,
    };
};

// Universal syscall handler with dynamic configuration
const SyscallHandler = struct {
    number: u32,
    name: []const u8,
    category: SyscallCategory,
    handler: *const fn ([6]usize) SyscallResult,
    implemented: bool,
    can_stub: bool,
    performance_critical: bool,
    enabled: bool,
};

pub const UniversalSyscallCompat = struct {
    handlers: std.HashMap(u32, SyscallHandler, std.hash_map.DefaultContext(u32), std.hash_map.default_max_load_percentage),
    enabled_categories: std.HashMap(SyscallCategory, bool, std.hash_map.DefaultContext(SyscallCategory), std.hash_map.default_max_load_percentage),
    allocator: std.mem.Allocator,

    // Current binary configuration
    current_profile: ?SyscallProfile = null,
    current_binary_type: []const u8 = "",

    // Statistics
    syscall_counts: std.HashMap(u32, u64, std.hash_map.DefaultContext(u32), std.hash_map.default_max_load_percentage),
    total_syscalls: u64 = 0,
    stubbed_syscalls: u64 = 0,
    failed_syscalls: u64 = 0,

    pub fn init(allocator: std.mem.Allocator) !UniversalSyscallCompat {
        var compat = UniversalSyscallCompat{
            .handlers = std.HashMap(u32, SyscallHandler, std.hash_map.DefaultContext(u32), std.hash_map.default_max_load_percentage).init(allocator),
            .enabled_categories = std.HashMap(SyscallCategory, bool, std.hash_map.DefaultContext(SyscallCategory), std.hash_map.default_max_load_percentage).init(allocator),
            .syscall_counts = std.HashMap(u32, u64, std.hash_map.DefaultContext(u32), std.hash_map.default_max_load_percentage).init(allocator),
            .allocator = allocator,
        };

        // Initialize all syscall categories as disabled
        inline for (std.meta.fields(SyscallCategory)) |field| {
            try compat.enabled_categories.put(@enumFromInt(field.value), false);
        }

        // Register all available syscalls
        try compat.register_all_syscalls();

        log.info("Universal syscall compatibility layer initialized");
        return compat;
    }

    pub fn deinit(self: *UniversalSyscallCompat) void {
        self.handlers.deinit();
        self.enabled_categories.deinit();
        self.syscall_counts.deinit();
    }

    // Configure syscalls for specific binary type
    pub fn configure_for_binary(self: *UniversalSyscallCompat, binary_name: []const u8) !void {
        const profile = self.detect_binary_profile(binary_name);
        self.current_profile = profile;
        self.current_binary_type = binary_name;

        // Enable required categories
        for (profile.required_categories) |category| {
            try self.enabled_categories.put(category, true);
            try self.enable_syscalls_for_category(category);
        }

        // Enable optional categories
        for (profile.optional_categories) |category| {
            try self.enabled_categories.put(category, true);
            try self.enable_syscalls_for_category(category);
        }

        // Mark critical syscalls
        for (profile.critical_syscalls) |syscall_num| {
            if (self.handlers.getPtr(syscall_num)) |handler| {
                handler.enabled = true;
            }
        }

        // Mark performance critical syscalls
        for (profile.performance_critical) |syscall_num| {
            if (self.handlers.getPtr(syscall_num)) |handler| {
                handler.performance_critical = true;
            }
        }

        log.info("Configured syscalls for binary: {s} ({s})", .{ binary_name, @tagName(profile.binary_category) });
        log.info("  Required categories: {}", .{profile.required_categories.len});
        log.info("  Critical syscalls: {}", .{profile.critical_syscalls.len});
        log.info("  Memory requirement: {} MB", .{profile.memory_requirements});
        log.info("  Expected FD count: {}", .{profile.expected_fd_count});
    }

    fn detect_binary_profile(self: *UniversalSyscallCompat, binary_name: []const u8) SyscallProfile {
        _ = self;

        // Simple name-based detection (in real implementation, would analyze ELF)
        if (std.mem.indexOf(u8, binary_name, "redis") != null) return UNIVERSAL_PROFILES.REDIS_SERVER;
        if (std.mem.indexOf(u8, binary_name, "nginx") != null) return UNIVERSAL_PROFILES.NGINX_SERVER;
        if (std.mem.indexOf(u8, binary_name, "node") != null) return UNIVERSAL_PROFILES.NODEJS_RUNTIME;
        if (std.mem.indexOf(u8, binary_name, "python") != null) return UNIVERSAL_PROFILES.PYTHON_INTERPRETER;
        if (std.mem.indexOf(u8, binary_name, "sqlite") != null) return UNIVERSAL_PROFILES.SQLITE_DATABASE;

        // Check for common CLI patterns
        if (std.mem.indexOf(u8, binary_name, "ls") != null or
            std.mem.indexOf(u8, binary_name, "cat") != null or
            std.mem.indexOf(u8, binary_name, "grep") != null or
            std.mem.indexOf(u8, binary_name, "awk") != null) {
            return UNIVERSAL_PROFILES.CLI_TOOL;
        }

        return UNIVERSAL_PROFILES.GENERAL_APPLICATION;
    }

    fn enable_syscalls_for_category(self: *UniversalSyscallCompat, category: SyscallCategory) !void {
        var iterator = self.handlers.iterator();
        while (iterator.next()) |entry| {
            if (entry.value_ptr.category == category) {
                entry.value_ptr.enabled = true;
            }
        }
    }

    pub fn handle_syscall(self: *UniversalSyscallCompat, syscall_num: u32, args: [6]usize) SyscallResult {
        self.total_syscalls += 1;

        // Update statistics
        const count = self.syscall_counts.get(syscall_num) orelse 0;
        self.syscall_counts.put(syscall_num, count + 1) catch {};

        if (self.handlers.get(syscall_num)) |handler| {
            if (!handler.enabled) {
                if (handler.can_stub) {
                    self.stubbed_syscalls += 1;
                    log.debug("Stubbing syscall {s}({})", .{ handler.name, syscall_num });
                    return SyscallResult{ .stub = 0 };
                } else {
                    self.failed_syscalls += 1;
                    log.warn("Disabled critical syscall {s}({})", .{ handler.name, syscall_num });
                    return SyscallResult{ .err = -38 }; // ENOSYS
                }
            }

            const result = handler.handler(args);

            if (std.log.level == .debug) {
                log.debug("Syscall {s}({}) -> {}", .{ handler.name, syscall_num, result });
            }

            return result;
        } else {
            self.failed_syscalls += 1;
            log.warn("Unknown syscall: {} (args: {})", .{ syscall_num, args });
            return SyscallResult{ .err = -38 }; // ENOSYS
        }
    }

    fn register_all_syscalls(self: *UniversalSyscallCompat) !void {
        // Core I/O syscalls
        try self.register_syscall(0, "read", .core_io, sys_read, true, false);
        try self.register_syscall(1, "write", .core_io, sys_write, true, false);
        try self.register_syscall(2, "open", .core_io, sys_open, true, false);
        try self.register_syscall(3, "close", .core_io, sys_close, true, false);
        try self.register_syscall(8, "lseek", .core_io, sys_lseek, true, false);

        // Memory management
        try self.register_syscall(9, "mmap", .memory_management, sys_mmap, true, false);
        try self.register_syscall(11, "munmap", .memory_management, sys_munmap, true, false);
        try self.register_syscall(12, "brk", .memory_management, sys_brk, true, false);
        try self.register_syscall(10, "mprotect", .memory_management, sys_mprotect, true, false);

        // Filesystem
        try self.register_syscall(4, "stat", .filesystem, sys_stat, true, false);
        try self.register_syscall(5, "fstat", .filesystem, sys_fstat, true, false);
        try self.register_syscall(21, "access", .filesystem, sys_access, true, false);
        try self.register_syscall(83, "mkdir", .filesystem, sys_mkdir, true, false);
        try self.register_syscall(87, "unlink", .filesystem, sys_unlink, true, false);

        // Networking
        try self.register_syscall(41, "socket", .networking, sys_socket, true, false);
        try self.register_syscall(49, "bind", .networking, sys_bind, true, false);
        try self.register_syscall(50, "listen", .networking, sys_listen, true, false);
        try self.register_syscall(43, "accept", .networking, sys_accept, true, false);
        try self.register_syscall(288, "accept4", .networking, sys_accept4, true, false);
        try self.register_syscall(42, "connect", .networking, sys_connect, true, false);

        // Event handling
        try self.register_syscall(213, "epoll_create", .event_handling, sys_epoll_create, true, false);
        try self.register_syscall(291, "epoll_create1", .event_handling, sys_epoll_create1, true, false);
        try self.register_syscall(233, "epoll_ctl", .event_handling, sys_epoll_ctl, true, false);
        try self.register_syscall(232, "epoll_wait", .event_handling, sys_epoll_wait, true, false);
        try self.register_syscall(7, "poll", .event_handling, sys_poll, true, false);

        // Time operations
        try self.register_syscall(201, "time", .time_operations, sys_time, true, false);
        try self.register_syscall(96, "gettimeofday", .time_operations, sys_gettimeofday, true, false);
        try self.register_syscall(228, "clock_gettime", .time_operations, sys_clock_gettime, true, false);

        // Process management (most can be safely stubbed in unikernel)
        try self.register_syscall(39, "getpid", .process_management, sys_getpid_stub, true, true);
        try self.register_syscall(102, "getuid", .process_management, sys_getuid_stub, true, true);
        try self.register_syscall(104, "getgid", .process_management, sys_getgid_stub, true, true);
        try self.register_syscall(107, "geteuid", .process_management, sys_geteuid_stub, true, true);
        try self.register_syscall(108, "getegid", .process_management, sys_getegid_stub, true, true);

        // Signal handling
        try self.register_syscall(13, "rt_sigaction", .signal_handling, sys_rt_sigaction, true, false);
        try self.register_syscall(14, "rt_sigprocmask", .signal_handling, sys_rt_sigprocmask, true, false);

        // Exit syscalls (always enabled)
        try self.register_syscall(60, "exit", .core_io, sys_exit, true, false);
        try self.register_syscall(231, "exit_group", .core_io, sys_exit_group, true, false);

        log.info("Registered {} universal syscalls", .{self.handlers.count()});
    }

    fn register_syscall(self: *UniversalSyscallCompat, number: u32, name: []const u8, category: SyscallCategory, handler: *const fn ([6]usize) SyscallResult, implemented: bool, can_stub: bool) !void {
        const syscall_handler = SyscallHandler{
            .number = number,
            .name = name,
            .category = category,
            .handler = handler,
            .implemented = implemented,
            .can_stub = can_stub,
            .performance_critical = false,
            .enabled = false, // Will be enabled based on binary profile
        };
        try self.handlers.put(number, syscall_handler);
    }

    pub fn get_compatibility_stats(self: *const UniversalSyscallCompat) UniversalSyscallStats {
        var enabled_count: u32 = 0;
        var critical_count: u32 = 0;
        var stubbed_count: u32 = 0;

        var iterator = self.handlers.iterator();
        while (iterator.next()) |entry| {
            if (entry.value_ptr.enabled) enabled_count += 1;
            if (entry.value_ptr.performance_critical) critical_count += 1;
            if (entry.value_ptr.can_stub) stubbed_count += 1;
        }

        return UniversalSyscallStats{
            .total_registered = @intCast(self.handlers.count()),
            .enabled_count = enabled_count,
            .critical_count = critical_count,
            .stubbed_count = stubbed_count,
            .total_calls = self.total_syscalls,
            .successful_stubs = self.stubbed_syscalls,
            .failed_calls = self.failed_syscalls,
            .binary_type = self.current_binary_type,
            .memory_requirement = if (self.current_profile) |p| p.memory_requirements else 0,
        };
    }
};

pub const UniversalSyscallStats = struct {
    total_registered: u32,
    enabled_count: u32,
    critical_count: u32,
    stubbed_count: u32,
    total_calls: u64,
    successful_stubs: u64,
    failed_calls: u64,
    binary_type: []const u8,
    memory_requirement: u32,
};

// Syscall implementations (simplified for demonstration)
fn sys_read(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .success = 0 };
}

fn sys_write(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .success = 0 };
}

fn sys_open(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .success = 3 };
}

fn sys_close(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .success = 0 };
}

fn sys_lseek(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .success = 0 };
}

fn sys_stat(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .success = 0 };
}

fn sys_fstat(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .success = 0 };
}

fn sys_access(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .success = 0 };
}

fn sys_mkdir(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .success = 0 };
}

fn sys_unlink(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .success = 0 };
}

fn sys_mmap(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .success = 0x100000 };
}

fn sys_munmap(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .success = 0 };
}

fn sys_brk(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .success = 0x200000 };
}

fn sys_mprotect(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .success = 0 };
}

fn sys_socket(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .success = 4 };
}

fn sys_bind(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .success = 0 };
}

fn sys_listen(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .success = 0 };
}

fn sys_accept(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .success = 5 };
}

fn sys_accept4(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .success = 5 };
}

fn sys_connect(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .success = 0 };
}

fn sys_epoll_create(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .success = 6 };
}

fn sys_epoll_create1(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .success = 6 };
}

fn sys_epoll_ctl(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .success = 0 };
}

fn sys_epoll_wait(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .success = 0 };
}

fn sys_poll(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .success = 0 };
}

fn sys_time(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .success = 1640995200 };
}

fn sys_gettimeofday(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .success = 0 };
}

fn sys_clock_gettime(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .success = 0 };
}

fn sys_rt_sigaction(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .success = 0 };
}

fn sys_rt_sigprocmask(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .success = 0 };
}

fn sys_exit(args: [6]usize) SyscallResult {
    const exit_code = args[0];
    log.info("Process exit with code: {}", .{exit_code});
    return SyscallResult{ .success = 0 };
}

fn sys_exit_group(args: [6]usize) SyscallResult {
    const exit_code = args[0];
    log.info("Process group exit with code: {}", .{exit_code});
    return SyscallResult{ .success = 0 };
}

// Stubbed syscalls for unikernel environment
fn sys_getpid_stub(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .stub = 1 };
}

fn sys_getuid_stub(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .stub = 0 };
}

fn sys_getgid_stub(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .stub = 0 };
}

fn sys_geteuid_stub(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .stub = 0 };
}

fn sys_getegid_stub(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .stub = 0 };
}

// Global universal syscall handler
var global_universal_syscall_compat: ?UniversalSyscallCompat = null;

pub fn get_global_universal_syscall_compat() *UniversalSyscallCompat {
    return &global_universal_syscall_compat.?;
}

// Module implementation for universal syscalls
fn init() mod.ModuleError!void {
    global_universal_syscall_compat = UniversalSyscallCompat.init(std.heap.page_allocator) catch |err| switch (err) {
        error.OutOfMemory => return mod.ModuleError.InitializationFailed,
        else => return mod.ModuleError.InitializationFailed,
    };

    log.info("Universal syscall compatibility module initialized");
}

fn deinit() void {
    if (global_universal_syscall_compat) |*compat| {
        compat.deinit();
        global_universal_syscall_compat = null;
    }
    log.info("Universal syscall compatibility module deinitialized");
}

pub fn create_module() mod.ZigKernModule {
    return mod.ZigKernModule{
        .api = mod.ModuleAPI{
            .name = "universal_syscalls",
            .version = "2.0.0",
            .description = "ZigKern Universal Linux syscall compatibility layer",
            .dependencies = &[_][]const u8{"memory"},
            .init = init,
            .deinit = deinit,
            .provides_syscalls = true,
        },
    };
}