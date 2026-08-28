// ZigKern Modular Architecture Framework
// Inspired by Unikraft's micro-library approach

const std = @import("std");
const log = std.log;

pub const ModuleError = error{
    DependencyNotFound,
    InitializationFailed,
    AlreadyInitialized,
    CircularDependency,
};

pub const ModuleState = enum {
    uninitialized,
    initializing,
    initialized,
    failed,
};

pub const ModuleAPI = struct {
    name: []const u8,
    version: []const u8,
    description: []const u8,
    dependencies: []const []const u8,

    // Lifecycle callbacks
    init: ?*const fn() ModuleError!void,
    deinit: ?*const fn() void,

    // Optional configuration
    config_init: ?*const fn(*anyopaque) ModuleError!void,

    // Module capabilities
    provides_syscalls: bool = false,
    provides_networking: bool = false,
    provides_memory: bool = false,
    provides_storage: bool = false,
};

pub const ZigKernModule = struct {
    api: ModuleAPI,
    state: ModuleState = .uninitialized,
    implementation: ?*anyopaque = null,
    config: ?*anyopaque = null,

    pub fn init(self: *ZigKernModule) ModuleError!void {
        if (self.state == .initialized) {
            return ModuleError.AlreadyInitialized;
        }

        self.state = .initializing;

        if (self.api.init) |init_fn| {
            init_fn() catch |err| {
                self.state = .failed;
                return err;
            };
        }

        self.state = .initialized;
        log.info("Module initialized: {s} v{s}", .{ self.api.name, self.api.version });
    }

    pub fn deinit(self: *ZigKernModule) void {
        if (self.state == .initialized) {
            if (self.api.deinit) |deinit_fn| {
                deinit_fn();
            }
            self.state = .uninitialized;
            log.info("Module deinitialized: {s}", .{self.api.name});
        }
    }

    pub fn is_ready(self: *const ZigKernModule) bool {
        return self.state == .initialized;
    }
};

pub const ModuleRegistry = struct {
    modules: std.ArrayList(*ZigKernModule),
    allocator: std.mem.Allocator,

    pub fn init(allocator: std.mem.Allocator) ModuleRegistry {
        return ModuleRegistry{
            .modules = std.ArrayList(*ZigKernModule).init(allocator),
            .allocator = allocator,
        };
    }

    pub fn deinit(self: *ModuleRegistry) void {
        // Deinitialize modules in reverse order
        var i = self.modules.items.len;
        while (i > 0) {
            i -= 1;
            self.modules.items[i].deinit();
        }
        self.modules.deinit();
    }

    pub fn register(self: *ModuleRegistry, module: *ZigKernModule) !void {
        try self.modules.append(module);
        log.info("Module registered: {s}", .{module.api.name});
    }

    pub fn find_module(self: *const ModuleRegistry, name: []const u8) ?*ZigKernModule {
        for (self.modules.items) |module| {
            if (std.mem.eql(u8, module.api.name, name)) {
                return module;
            }
        }
        return null;
    }

    pub fn init_all(self: *ModuleRegistry) ModuleError!void {
        // Topological sort for dependency resolution
        var init_order = std.ArrayList(*ZigKernModule).init(self.allocator);
        defer init_order.deinit();

        try self.resolve_dependencies(&init_order);

        // Initialize modules in dependency order
        for (init_order.items) |module| {
            try module.init();
        }

        log.info("All modules initialized successfully");
    }

    fn resolve_dependencies(self: *ModuleRegistry, init_order: *std.ArrayList(*ZigKernModule)) ModuleError!void {
        var visited = std.StringHashMap(bool).init(self.allocator);
        defer visited.deinit();

        var visiting = std.StringHashMap(bool).init(self.allocator);
        defer visiting.deinit();

        // Depth-first search for topological sorting
        for (self.modules.items) |module| {
            if (!visited.contains(module.api.name)) {
                try self.visit_module(module, &visited, &visiting, init_order);
            }
        }
    }

    fn visit_module(
        self: *ModuleRegistry,
        module: *ZigKernModule,
        visited: *std.StringHashMap(bool),
        visiting: *std.StringHashMap(bool),
        init_order: *std.ArrayList(*ZigKernModule),
    ) ModuleError!void {
        if (visiting.contains(module.api.name)) {
            log.err("Circular dependency detected involving module: {s}", .{module.api.name});
            return ModuleError.CircularDependency;
        }

        if (visited.contains(module.api.name)) {
            return;
        }

        try visiting.put(module.api.name, true);

        // Visit dependencies first
        for (module.api.dependencies) |dep_name| {
            const dep_module = self.find_module(dep_name) orelse {
                log.err("Dependency not found: {s} (required by {s})", .{ dep_name, module.api.name });
                return ModuleError.DependencyNotFound;
            };
            try self.visit_module(dep_module, visited, visiting, init_order);
        }

        _ = visiting.remove(module.api.name);
        try visited.put(module.api.name, true);
        try init_order.append(module);
    }

    pub fn get_modules_by_capability(self: *const ModuleRegistry, capability: enum { syscalls, networking, memory, storage }) []const *ZigKernModule {
        var result = std.ArrayList(*ZigKernModule).init(self.allocator);

        for (self.modules.items) |module| {
            const provides = switch (capability) {
                .syscalls => module.api.provides_syscalls,
                .networking => module.api.provides_networking,
                .memory => module.api.provides_memory,
                .storage => module.api.provides_storage,
            };

            if (provides and module.is_ready()) {
                result.append(module) catch continue;
            }
        }

        return result.toOwnedSlice() catch &[_]*ZigKernModule{};
    }
};

// Configuration system for modules
pub const ModuleConfig = struct {
    // Global configuration
    target_arch: enum { x86, x86_64, aarch64 } = .x86_64,
    build_mode: enum { debug, release, redis_optimized } = .debug,

    // Feature flags
    enable_syscall_compat: bool = true,
    enable_networking: bool = true,
    enable_redis_optimizations: bool = false,

    // Performance tuning
    syscall_count_limit: u32 = 71,  // Redis minimum
    memory_pool_size_mb: u32 = 64,
    network_buffer_size_kb: u32 = 64,

    pub fn for_redis() ModuleConfig {
        return ModuleConfig{
            .build_mode = .redis_optimized,
            .enable_redis_optimizations = true,
            .syscall_count_limit = 71,
            .memory_pool_size_mb = 64,
            .network_buffer_size_kb = 64,
        };
    }

    pub fn for_development() ModuleConfig {
        return ModuleConfig{
            .build_mode = .debug,
            .enable_syscall_compat = true,
            .syscall_count_limit = 160,  // More syscalls for debugging
            .memory_pool_size_mb = 128,
        };
    }
};

// Helper macros for module definition
pub fn define_module(comptime name: []const u8, comptime deps: []const []const u8) type {
    return struct {
        pub const module_name = name;
        pub const dependencies = deps;

        pub fn create_module() ZigKernModule {
            return ZigKernModule{
                .api = ModuleAPI{
                    .name = name,
                    .version = "1.0.0",
                    .description = "ZigKern " ++ name ++ " module",
                    .dependencies = deps,
                    .init = init,
                    .deinit = deinit,
                },
            };
        }

        // These must be implemented by the module
        fn init() ModuleError!void {
            @compileError("Module " ++ name ++ " must implement init() function");
        }

        fn deinit() void {
            @compileError("Module " ++ name ++ " must implement deinit() function");
        }
    };
}

// Global module registry
var global_registry: ?ModuleRegistry = null;

pub fn get_global_registry() *ModuleRegistry {
    return &global_registry.?;
}

pub fn init_module_system(allocator: std.mem.Allocator) void {
    global_registry = ModuleRegistry.init(allocator);
    log.info("ZigKern module system initialized");
}

pub fn deinit_module_system() void {
    if (global_registry) |*registry| {
        registry.deinit();
        global_registry = null;
        log.info("ZigKern module system deinitialized");
    }
}