// ZigKern Modular Syscall Plugin System
// Allows dynamic addition of syscall support based on demand

const std = @import("std");
const mod = @import("mod");
const universal_syscalls = @import("universal_syscalls");

// Plugin system for modular syscall expansion
pub const SyscallPlugin = struct {
    name: []const u8,
    version: []const u8,
    description: []const u8,
    category: universal_syscalls.SyscallCategory,
    syscalls: []const SyscallDefinition,
    dependencies: []const []const u8,
    priority: PluginPriority,
    enabled: bool,

    // Plugin lifecycle
    init_fn: ?*const fn() bool,
    deinit_fn: ?*const fn() void,
    configure_fn: ?*const fn(*const PluginConfig) bool,
};

pub const SyscallDefinition = struct {
    number: u32,
    name: []const u8,
    handler: *const fn([6]usize) universal_syscalls.SyscallResult,
    required_capabilities: []const SystemCapability,
    performance_critical: bool,
    can_stub: bool,
    documentation: []const u8,
};

pub const PluginPriority = enum {
    critical,      // Core functionality (read, write, exit)
    high,          // Essential for most apps (mmap, socket)
    medium,        // Common but optional (epoll, sendfile)
    low,           // Specialized features (ptrace, perf)
    experimental,  // New/testing syscalls
};

pub const SystemCapability = enum {
    memory_management,
    network_access,
    filesystem_access,
    process_control,
    time_access,
    debugging_support,
    security_features,
    advanced_io,
    container_support,
    gpu_acceleration,
};

pub const PluginConfig = struct {
    enable_optimizations: bool,
    memory_limit_mb: u32,
    max_file_descriptors: u32,
    allowed_capabilities: []const SystemCapability,
    performance_mode: PerformanceMode,
};

pub const PerformanceMode = enum {
    minimal,       // Absolute minimum syscalls
    balanced,      // Good performance/feature balance
    full_featured, // All available features
    custom,        // User-defined selection
};

// Plugin registry for managing modular syscalls
pub const SyscallPluginRegistry = struct {
    plugins: std.ArrayList(SyscallPlugin),
    enabled_plugins: std.HashMap([]const u8, bool, std.hash_map.StringContext, std.hash_map.default_max_load_percentage),
    syscall_to_plugin: std.HashMap(u32, []const u8, std.hash_map.DefaultContext(u32), std.hash_map.default_max_load_percentage),
    allocator: std.mem.Allocator,

    pub fn init(allocator: std.mem.Allocator) !SyscallPluginRegistry {
        var registry = SyscallPluginRegistry{
            .plugins = std.ArrayList(SyscallPlugin).init(allocator),
            .enabled_plugins = std.HashMap([]const u8, bool, std.hash_map.StringContext, std.hash_map.default_max_load_percentage).init(allocator),
            .syscall_to_plugin = std.HashMap(u32, []const u8, std.hash_map.DefaultContext(u32), std.hash_map.default_max_load_percentage).init(allocator),
            .allocator = allocator,
        };

        // Register built-in plugin modules
        try registry.register_builtin_plugins();

        return registry;
    }

    pub fn deinit(self: *SyscallPluginRegistry) void {
        self.plugins.deinit();
        self.enabled_plugins.deinit();
        self.syscall_to_plugin.deinit();
    }

    pub fn register_plugin(self: *SyscallPluginRegistry, plugin: SyscallPlugin) !void {
        // Validate plugin
        if (!self.validate_plugin(&plugin)) {
            return error.InvalidPlugin;
        }

        // Check dependencies
        if (!try self.check_dependencies(&plugin)) {
            return error.MissingDependencies;
        }

        // Register syscalls
        for (plugin.syscalls) |syscall_def| {
            try self.syscall_to_plugin.put(syscall_def.number, plugin.name);
        }

        try self.plugins.append(plugin);
        try self.enabled_plugins.put(plugin.name, false); // Disabled by default

        std.log.info("Registered plugin: {s} v{s} ({} syscalls)", .{ plugin.name, plugin.version, plugin.syscalls.len });
    }

    pub fn enable_plugin(self: *SyscallPluginRegistry, plugin_name: []const u8) !void {
        // Find plugin
        var plugin_found = false;
        for (self.plugins.items) |*plugin| {
            if (std.mem.eql(u8, plugin.name, plugin_name)) {
                plugin_found = true;
                if (plugin.init_fn) |init_fn| {
                    if (!init_fn()) {
                        return error.PluginInitFailed;
                    }
                }
                plugin.enabled = true;
                try self.enabled_plugins.put(plugin_name, true);
                std.log.info("Enabled plugin: {s}", .{plugin_name});
                break;
            }
        }

        if (!plugin_found) {
            return error.PluginNotFound;
        }
    }

    pub fn enable_plugins_for_application(self: *SyscallPluginRegistry, app_type: ApplicationType) !void {
        const required_plugins = get_required_plugins_for_app(app_type);

        for (required_plugins) |plugin_name| {
            try self.enable_plugin(plugin_name);
        }

        std.log.info("Enabled {} plugins for {s} application", .{ required_plugins.len, @tagName(app_type) });
    }

    fn register_builtin_plugins(self: *SyscallPluginRegistry) !void {
        // Core I/O Plugin (always required)
        try self.register_plugin(CORE_IO_PLUGIN);

        // Memory Management Plugin
        try self.register_plugin(MEMORY_PLUGIN);

        // Basic Networking Plugin
        try self.register_plugin(BASIC_NETWORK_PLUGIN);

        // Filesystem Plugin
        try self.register_plugin(FILESYSTEM_PLUGIN);

        // Advanced Networking Plugin
        try self.register_plugin(ADVANCED_NETWORK_PLUGIN);

        // Web Framework Support Plugin
        try self.register_plugin(WEB_FRAMEWORK_PLUGIN);

        // Runtime Environment Plugin
        try self.register_plugin(RUNTIME_ENV_PLUGIN);

        // Development Tools Plugin
        try self.register_plugin(DEV_TOOLS_PLUGIN);
    }

    fn validate_plugin(self: *SyscallPluginRegistry, plugin: *const SyscallPlugin) bool {
        _ = self;

        // Check for syscall conflicts
        for (plugin.syscalls) |syscall_def| {
            if (self.syscall_to_plugin.contains(syscall_def.number)) {
                std.log.warn("Syscall {} already registered by another plugin", .{syscall_def.number});
                return false;
            }
        }

        return true;
    }

    fn check_dependencies(self: *SyscallPluginRegistry, plugin: *const SyscallPlugin) !bool {
        for (plugin.dependencies) |dep_name| {
            if (!self.enabled_plugins.contains(dep_name)) {
                std.log.warn("Plugin {s} requires dependency: {s}", .{ plugin.name, dep_name });
                return false;
            }
        }
        return true;
    }
};

// Application types for modular syscall selection
pub const ApplicationType = enum {
    stateless_web_python,    // Flask, FastAPI, Django
    stateless_web_ruby,      // Sinatra, Rails API
    stateless_web_java,      // Spring Boot, Micronaut
    stateless_web_nodejs,    // Express, Fastify
    stateless_web_go,        // Gin, Fiber
    stateless_web_rust,      // Actix, Warp
    microservice_api,        // REST/GraphQL APIs
    database_service,        // Redis, PostgreSQL
    message_queue,           // RabbitMQ, Kafka
    cli_tool,               // Command line utilities
    batch_processor,        // Data processing jobs
    realtime_service,       // WebSocket servers
};

fn get_required_plugins_for_app(app_type: ApplicationType) []const []const u8 {
    return switch (app_type) {
        .stateless_web_python => &[_][]const u8{ "core_io", "memory", "basic_network", "web_framework", "runtime_env" },
        .stateless_web_ruby => &[_][]const u8{ "core_io", "memory", "basic_network", "web_framework", "runtime_env" },
        .stateless_web_java => &[_][]const u8{ "core_io", "memory", "basic_network", "web_framework", "runtime_env", "advanced_network" },
        .stateless_web_nodejs => &[_][]const u8{ "core_io", "memory", "basic_network", "web_framework", "advanced_network" },
        .stateless_web_go => &[_][]const u8{ "core_io", "memory", "basic_network", "web_framework" },
        .stateless_web_rust => &[_][]const u8{ "core_io", "memory", "basic_network", "web_framework" },
        .microservice_api => &[_][]const u8{ "core_io", "memory", "basic_network", "web_framework" },
        .database_service => &[_][]const u8{ "core_io", "memory", "filesystem", "basic_network" },
        .message_queue => &[_][]const u8{ "core_io", "memory", "advanced_network", "filesystem" },
        .cli_tool => &[_][]const u8{ "core_io", "memory" },
        .batch_processor => &[_][]const u8{ "core_io", "memory", "filesystem" },
        .realtime_service => &[_][]const u8{ "core_io", "memory", "advanced_network", "web_framework" },
    };
}

// Built-in Plugin Definitions

const CORE_IO_PLUGIN = SyscallPlugin{
    .name = "core_io",
    .version = "1.0.0",
    .description = "Essential I/O syscalls (read, write, open, close)",
    .category = .core_io,
    .syscalls = &[_]SyscallDefinition{
        .{ .number = 0, .name = "read", .handler = sys_read, .required_capabilities = &[_]SystemCapability{}, .performance_critical = true, .can_stub = false, .documentation = "Read from file descriptor" },
        .{ .number = 1, .name = "write", .handler = sys_write, .required_capabilities = &[_]SystemCapability{}, .performance_critical = true, .can_stub = false, .documentation = "Write to file descriptor" },
        .{ .number = 2, .name = "open", .handler = sys_open, .required_capabilities = &[_]SystemCapability{.filesystem_access}, .performance_critical = false, .can_stub = false, .documentation = "Open file" },
        .{ .number = 3, .name = "close", .handler = sys_close, .required_capabilities = &[_]SystemCapability{}, .performance_critical = false, .can_stub = false, .documentation = "Close file descriptor" },
        .{ .number = 60, .name = "exit", .handler = sys_exit, .required_capabilities = &[_]SystemCapability{}, .performance_critical = false, .can_stub = false, .documentation = "Exit process" },
    },
    .dependencies = &[_][]const u8{},
    .priority = .critical,
    .enabled = false,
    .init_fn = null,
    .deinit_fn = null,
    .configure_fn = null,
};

const MEMORY_PLUGIN = SyscallPlugin{
    .name = "memory",
    .version = "1.0.0",
    .description = "Memory management syscalls (mmap, munmap, brk)",
    .category = .memory_management,
    .syscalls = &[_]SyscallDefinition{
        .{ .number = 9, .name = "mmap", .handler = sys_mmap, .required_capabilities = &[_]SystemCapability{.memory_management}, .performance_critical = true, .can_stub = false, .documentation = "Map memory" },
        .{ .number = 11, .name = "munmap", .handler = sys_munmap, .required_capabilities = &[_]SystemCapability{.memory_management}, .performance_critical = true, .can_stub = false, .documentation = "Unmap memory" },
        .{ .number = 12, .name = "brk", .handler = sys_brk, .required_capabilities = &[_]SystemCapability{.memory_management}, .performance_critical = true, .can_stub = false, .documentation = "Change program break" },
        .{ .number = 10, .name = "mprotect", .handler = sys_mprotect, .required_capabilities = &[_]SystemCapability{.memory_management}, .performance_critical = false, .can_stub = false, .documentation = "Change memory protection" },
    },
    .dependencies = &[_][]const u8{"core_io"},
    .priority = .critical,
    .enabled = false,
    .init_fn = null,
    .deinit_fn = null,
    .configure_fn = null,
};

const BASIC_NETWORK_PLUGIN = SyscallPlugin{
    .name = "basic_network",
    .version = "1.0.0",
    .description = "Basic networking syscalls (socket, bind, listen, accept)",
    .category = .networking,
    .syscalls = &[_]SyscallDefinition{
        .{ .number = 41, .name = "socket", .handler = sys_socket, .required_capabilities = &[_]SystemCapability{.network_access}, .performance_critical = false, .can_stub = false, .documentation = "Create socket" },
        .{ .number = 49, .name = "bind", .handler = sys_bind, .required_capabilities = &[_]SystemCapability{.network_access}, .performance_critical = false, .can_stub = false, .documentation = "Bind socket to address" },
        .{ .number = 50, .name = "listen", .handler = sys_listen, .required_capabilities = &[_]SystemCapability{.network_access}, .performance_critical = false, .can_stub = false, .documentation = "Listen for connections" },
        .{ .number = 43, .name = "accept", .handler = sys_accept, .required_capabilities = &[_]SystemCapability{.network_access}, .performance_critical = true, .can_stub = false, .documentation = "Accept connection" },
        .{ .number = 288, .name = "accept4", .handler = sys_accept4, .required_capabilities = &[_]SystemCapability{.network_access}, .performance_critical = true, .can_stub = false, .documentation = "Accept connection with flags" },
    },
    .dependencies = &[_][]const u8{"core_io"},
    .priority = .high,
    .enabled = false,
    .init_fn = null,
    .deinit_fn = null,
    .configure_fn = null,
};

const WEB_FRAMEWORK_PLUGIN = SyscallPlugin{
    .name = "web_framework",
    .version = "1.0.0",
    .description = "Web framework specific syscalls (sendfile, splice, epoll)",
    .category = .advanced_io,
    .syscalls = &[_]SyscallDefinition{
        .{ .number = 40, .name = "sendfile", .handler = sys_sendfile, .required_capabilities = &[_]SystemCapability{.advanced_io}, .performance_critical = true, .can_stub = false, .documentation = "Send file efficiently" },
        .{ .number = 213, .name = "epoll_create", .handler = sys_epoll_create, .required_capabilities = &[_]SystemCapability{.advanced_io}, .performance_critical = true, .can_stub = false, .documentation = "Create epoll instance" },
        .{ .number = 232, .name = "epoll_wait", .handler = sys_epoll_wait, .required_capabilities = &[_]SystemCapability{.advanced_io}, .performance_critical = true, .can_stub = false, .documentation = "Wait for epoll events" },
        .{ .number = 233, .name = "epoll_ctl", .handler = sys_epoll_ctl, .required_capabilities = &[_]SystemCapability{.advanced_io}, .performance_critical = false, .can_stub = false, .documentation = "Control epoll instance" },
        .{ .number = 275, .name = "splice", .handler = sys_splice, .required_capabilities = &[_]SystemCapability{.advanced_io}, .performance_critical = true, .can_stub = true, .documentation = "Move data between pipes/files" },
    },
    .dependencies = &[_][]const u8{"basic_network", "memory"},
    .priority = .medium,
    .enabled = false,
    .init_fn = null,
    .deinit_fn = null,
    .configure_fn = null,
};

const RUNTIME_ENV_PLUGIN = SyscallPlugin{
    .name = "runtime_env",
    .version = "1.0.0",
    .description = "Runtime environment syscalls for Python/Ruby/Java",
    .category = .process_management,
    .syscalls = &[_]SyscallDefinition{
        .{ .number = 56, .name = "clone", .handler = sys_clone_stub, .required_capabilities = &[_]SystemCapability{.process_control}, .performance_critical = false, .can_stub = true, .documentation = "Create thread (stubbed for unikernel)" },
        .{ .number = 158, .name = "arch_prctl", .handler = sys_arch_prctl, .required_capabilities = &[_]SystemCapability{.process_control}, .performance_critical = false, .can_stub = false, .documentation = "Architecture-specific process control" },
        .{ .number = 186, .name = "gettid", .handler = sys_gettid_stub, .required_capabilities = &[_]SystemCapability{.process_control}, .performance_critical = false, .can_stub = true, .documentation = "Get thread ID (stubbed)" },
        .{ .number = 202, .name = "futex", .handler = sys_futex_stub, .required_capabilities = &[_]SystemCapability{.process_control}, .performance_critical = false, .can_stub = true, .documentation = "Fast userspace mutex (stubbed)" },
    },
    .dependencies = &[_][]const u8{"memory"},
    .priority = .medium,
    .enabled = false,
    .init_fn = null,
    .deinit_fn = null,
    .configure_fn = null,
};

const FILESYSTEM_PLUGIN = SyscallPlugin{
    .name = "filesystem",
    .version = "1.0.0",
    .description = "Filesystem operations (stat, mkdir, unlink)",
    .category = .filesystem,
    .syscalls = &[_]SyscallDefinition{
        .{ .number = 4, .name = "stat", .handler = sys_stat, .required_capabilities = &[_]SystemCapability{.filesystem_access}, .performance_critical = false, .can_stub = false, .documentation = "Get file status" },
        .{ .number = 5, .name = "fstat", .handler = sys_fstat, .required_capabilities = &[_]SystemCapability{.filesystem_access}, .performance_critical = false, .can_stub = false, .documentation = "Get file status by fd" },
        .{ .number = 21, .name = "access", .handler = sys_access, .required_capabilities = &[_]SystemCapability{.filesystem_access}, .performance_critical = false, .can_stub = false, .documentation = "Check file permissions" },
        .{ .number = 83, .name = "mkdir", .handler = sys_mkdir, .required_capabilities = &[_]SystemCapability{.filesystem_access}, .performance_critical = false, .can_stub = false, .documentation = "Create directory" },
        .{ .number = 87, .name = "unlink", .handler = sys_unlink, .required_capabilities = &[_]SystemCapability{.filesystem_access}, .performance_critical = false, .can_stub = false, .documentation = "Remove file" },
    },
    .dependencies = &[_][]const u8{"core_io"},
    .priority = .high,
    .enabled = false,
    .init_fn = null,
    .deinit_fn = null,
    .configure_fn = null,
};

const ADVANCED_NETWORK_PLUGIN = SyscallPlugin{
    .name = "advanced_network",
    .version = "1.0.0",
    .description = "Advanced networking for high-performance web apps",
    .category = .networking,
    .syscalls = &[_]SyscallDefinition{
        .{ .number = 44, .name = "sendto", .handler = sys_sendto, .required_capabilities = &[_]SystemCapability{.network_access}, .performance_critical = true, .can_stub = false, .documentation = "Send data to specific address" },
        .{ .number = 45, .name = "recvfrom", .handler = sys_recvfrom, .required_capabilities = &[_]SystemCapability{.network_access}, .performance_critical = true, .can_stub = false, .documentation = "Receive data from specific address" },
        .{ .number = 46, .name = "sendmsg", .handler = sys_sendmsg, .required_capabilities = &[_]SystemCapability{.network_access}, .performance_critical = true, .can_stub = false, .documentation = "Send message" },
        .{ .number = 47, .name = "recvmsg", .handler = sys_recvmsg, .required_capabilities = &[_]SystemCapability{.network_access}, .performance_critical = true, .can_stub = false, .documentation = "Receive message" },
        .{ .number = 54, .name = "setsockopt", .handler = sys_setsockopt, .required_capabilities = &[_]SystemCapability{.network_access}, .performance_critical = false, .can_stub = false, .documentation = "Set socket options" },
        .{ .number = 55, .name = "getsockopt", .handler = sys_getsockopt, .required_capabilities = &[_]SystemCapability{.network_access}, .performance_critical = false, .can_stub = false, .documentation = "Get socket options" },
    },
    .dependencies = &[_][]const u8{"basic_network"},
    .priority = .medium,
    .enabled = false,
    .init_fn = null,
    .deinit_fn = null,
    .configure_fn = null,
};

const DEV_TOOLS_PLUGIN = SyscallPlugin{
    .name = "dev_tools",
    .version = "1.0.0",
    .description = "Development and debugging syscalls",
    .category = .debugging,
    .syscalls = &[_]SyscallDefinition{
        .{ .number = 101, .name = "ptrace", .handler = sys_ptrace_stub, .required_capabilities = &[_]SystemCapability{.debugging_support}, .performance_critical = false, .can_stub = true, .documentation = "Process tracing (stubbed)" },
        .{ .number = 298, .name = "perf_event_open", .handler = sys_perf_event_stub, .required_capabilities = &[_]SystemCapability{.debugging_support}, .performance_critical = false, .can_stub = true, .documentation = "Performance monitoring (stubbed)" },
        .{ .number = 157, .name = "prctl", .handler = sys_prctl_stub, .required_capabilities = &[_]SystemCapability{.process_control}, .performance_critical = false, .can_stub = true, .documentation = "Process control (stubbed)" },
    },
    .dependencies = &[_][]const u8{},
    .priority = .low,
    .enabled = false,
    .init_fn = null,
    .deinit_fn = null,
    .configure_fn = null,
};

// Placeholder syscall implementations (would be implemented properly)
fn sys_read(args: [6]usize) universal_syscalls.SyscallResult { _ = args; return .{ .success = 0 }; }
fn sys_write(args: [6]usize) universal_syscalls.SyscallResult { _ = args; return .{ .success = 0 }; }
fn sys_open(args: [6]usize) universal_syscalls.SyscallResult { _ = args; return .{ .success = 3 }; }
fn sys_close(args: [6]usize) universal_syscalls.SyscallResult { _ = args; return .{ .success = 0 }; }
fn sys_exit(args: [6]usize) universal_syscalls.SyscallResult { _ = args; return .{ .success = 0 }; }
fn sys_mmap(args: [6]usize) universal_syscalls.SyscallResult { _ = args; return .{ .success = 0x100000 }; }
fn sys_munmap(args: [6]usize) universal_syscalls.SyscallResult { _ = args; return .{ .success = 0 }; }
fn sys_brk(args: [6]usize) universal_syscalls.SyscallResult { _ = args; return .{ .success = 0x200000 }; }
fn sys_mprotect(args: [6]usize) universal_syscalls.SyscallResult { _ = args; return .{ .success = 0 }; }
fn sys_socket(args: [6]usize) universal_syscalls.SyscallResult { _ = args; return .{ .success = 4 }; }
fn sys_bind(args: [6]usize) universal_syscalls.SyscallResult { _ = args; return .{ .success = 0 }; }
fn sys_listen(args: [6]usize) universal_syscalls.SyscallResult { _ = args; return .{ .success = 0 }; }
fn sys_accept(args: [6]usize) universal_syscalls.SyscallResult { _ = args; return .{ .success = 5 }; }
fn sys_accept4(args: [6]usize) universal_syscalls.SyscallResult { _ = args; return .{ .success = 5 }; }
fn sys_sendfile(args: [6]usize) universal_syscalls.SyscallResult { _ = args; return .{ .success = 0 }; }
fn sys_epoll_create(args: [6]usize) universal_syscalls.SyscallResult { _ = args; return .{ .success = 6 }; }
fn sys_epoll_wait(args: [6]usize) universal_syscalls.SyscallResult { _ = args; return .{ .success = 0 }; }
fn sys_epoll_ctl(args: [6]usize) universal_syscalls.SyscallResult { _ = args; return .{ .success = 0 }; }
fn sys_splice(args: [6]usize) universal_syscalls.SyscallResult { _ = args; return .{ .success = 0 }; }
fn sys_stat(args: [6]usize) universal_syscalls.SyscallResult { _ = args; return .{ .success = 0 }; }
fn sys_fstat(args: [6]usize) universal_syscalls.SyscallResult { _ = args; return .{ .success = 0 }; }
fn sys_access(args: [6]usize) universal_syscalls.SyscallResult { _ = args; return .{ .success = 0 }; }
fn sys_mkdir(args: [6]usize) universal_syscalls.SyscallResult { _ = args; return .{ .success = 0 }; }
fn sys_unlink(args: [6]usize) universal_syscalls.SyscallResult { _ = args; return .{ .success = 0 }; }
fn sys_sendto(args: [6]usize) universal_syscalls.SyscallResult { _ = args; return .{ .success = 0 }; }
fn sys_recvfrom(args: [6]usize) universal_syscalls.SyscallResult { _ = args; return .{ .success = 0 }; }
fn sys_sendmsg(args: [6]usize) universal_syscalls.SyscallResult { _ = args; return .{ .success = 0 }; }
fn sys_recvmsg(args: [6]usize) universal_syscalls.SyscallResult { _ = args; return .{ .success = 0 }; }
fn sys_setsockopt(args: [6]usize) universal_syscalls.SyscallResult { _ = args; return .{ .success = 0 }; }
fn sys_getsockopt(args: [6]usize) universal_syscalls.SyscallResult { _ = args; return .{ .success = 0 }; }

// Stubbed syscalls for unikernel environment
fn sys_clone_stub(args: [6]usize) universal_syscalls.SyscallResult { _ = args; return .{ .stub = 0 }; }
fn sys_arch_prctl(args: [6]usize) universal_syscalls.SyscallResult { _ = args; return .{ .success = 0 }; }
fn sys_gettid_stub(args: [6]usize) universal_syscalls.SyscallResult { _ = args; return .{ .stub = 1 }; }
fn sys_futex_stub(args: [6]usize) universal_syscalls.SyscallResult { _ = args; return .{ .stub = 0 }; }
fn sys_ptrace_stub(args: [6]usize) universal_syscalls.SyscallResult { _ = args; return .{ .stub = 0 }; }
fn sys_perf_event_stub(args: [6]usize) universal_syscalls.SyscallResult { _ = args; return .{ .stub = 0 }; }
fn sys_prctl_stub(args: [6]usize) universal_syscalls.SyscallResult { _ = args; return .{ .stub = 0 }; }

// Global plugin registry
var global_plugin_registry: ?SyscallPluginRegistry = null;

pub fn get_global_plugin_registry() *SyscallPluginRegistry {
    return &global_plugin_registry.?;
}

// Module initialization
fn init() mod.ModuleError!void {
    global_plugin_registry = SyscallPluginRegistry.init(std.heap.page_allocator) catch |err| switch (err) {
        error.OutOfMemory => return mod.ModuleError.InitializationFailed,
        else => return mod.ModuleError.InitializationFailed,
    };

    std.log.info("Syscall plugin system initialized");
}

fn deinit() void {
    if (global_plugin_registry) |*registry| {
        registry.deinit();
        global_plugin_registry = null;
    }
    std.log.info("Syscall plugin system deinitialized");
}

pub fn create_module() mod.ZigKernModule {
    return mod.ZigKernModule{
        .api = mod.ModuleAPI{
            .name = "syscall_plugins",
            .version = "1.0.0",
            .description = "ZigKern modular syscall plugin system",
            .dependencies = &[_][]const u8{"universal_syscalls"},
            .init = init,
            .deinit = deinit,
            .provides_syscalls = true,
        },
    };
}