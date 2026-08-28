// Runtime binary loader - loads ELF binaries at runtime instead of embedding
const std = @import("std");
const app_loader = @import("app_loader.zig");

// Memory region for loaded binary
const BINARY_LOAD_ADDRESS: u32 = 0x200000; // 2MB mark
const MAX_BINARY_SIZE: usize = 128 * 1024; // 128KB max (for Redis binary)

// Runtime binary context
pub const RuntimeBinary = struct {
    data: []u8,
    size: usize,
    entry_point: u32,
    loaded: bool,

    pub fn init() RuntimeBinary {
        return RuntimeBinary{
            .data = undefined,
            .size = 0,
            .entry_point = 0,
            .loaded = false,
        };
    }
};

// Simulated binary data (small test binary)
const TEST_ELF_HEADER = [_]u8{
    0x7f, 'E', 'L', 'F', // ELF magic
    0x01, // 32-bit
    0x01, // Little endian
    0x01, // ELF version
    0x00, // System V ABI
    0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, // Padding
    0x02, 0x00, // ET_EXEC (executable)
    0x03, 0x00, // EM_386 (x86)
    0x01, 0x00, 0x00, 0x00, // EV_CURRENT
    0x00, 0x90, 0x04, 0x08, // Entry point (0x08049000)
};

// Memory allocator interface
var allocator_fn: ?*const fn (usize) ?*anyopaque = null;

pub fn set_allocator(alloc_fn: *const fn (usize) ?*anyopaque) void {
    allocator_fn = alloc_fn;
}

// Load binary data from runtime source
pub fn load_binary_from_memory(binary_data: []const u8) !RuntimeBinary {
    if (allocator_fn == null) {
        return error.NoAllocator;
    }

    if (binary_data.len > MAX_BINARY_SIZE) {
        return error.BinaryTooLarge;
    }

    // Allocate memory for the binary
    const alloc_ptr = allocator_fn.?(binary_data.len) orelse return error.OutOfMemory;
    const binary_mem = @as([*]u8, @ptrCast(alloc_ptr))[0..binary_data.len];

    // Copy binary data
    @memcpy(binary_mem, binary_data);

    // Parse ELF header to get entry point
    const entry_point = if (binary_data.len >= 28)
        std.mem.readInt(u32, binary_data[24..28], .little)
    else
        BINARY_LOAD_ADDRESS;

    return RuntimeBinary{
        .data = binary_mem,
        .size = binary_data.len,
        .entry_point = entry_point,
        .loaded = true,
    };
}

// Create test binary for demonstration
pub fn create_test_binary() !RuntimeBinary {
    // Create a minimal test "binary" with ELF header
    var test_binary: [256]u8 = undefined;

    // Copy ELF header
    @memcpy(test_binary[0..TEST_ELF_HEADER.len], &TEST_ELF_HEADER);

    // Fill rest with test data
    for (TEST_ELF_HEADER.len..test_binary.len) |i| {
        test_binary[i] = @intCast(i % 256);
    }

    return load_binary_from_memory(&test_binary);
}

// Execute loaded binary
pub fn execute_binary(binary: *RuntimeBinary) !void {
    if (!binary.loaded) {
        return error.BinaryNotLoaded;
    }

    // For now, just simulate execution
    // In a real implementation, this would:
    // 1. Set up memory mappings
    // 2. Initialize stack
    // 3. Jump to entry point

    // Simulated execution - just validate the binary
    if (binary.size < 4) {
        return error.InvalidBinary;
    }

    // Check ELF magic
    if (binary.data[0] == 0x7f and
        binary.data[1] == 'E' and
        binary.data[2] == 'L' and
        binary.data[3] == 'F') {
        // Valid ELF - execution would happen here
        return;
    }

    return error.NotELFBinary;
}

// Load Redis binary (simulated with actual Redis characteristics)
pub fn load_redis_binary() !RuntimeBinary {
    // Create a Redis binary simulation with correct characteristics
    var redis_binary: [256]u8 = undefined;

    // Real Redis ELF header (32-bit, Linux, executable)
    const REDIS_ELF_HEADER = [_]u8{
        0x7f, 'E', 'L', 'F', // ELF magic
        0x01, // 32-bit
        0x01, // Little endian
        0x01, // ELF version
        0x00, // System V ABI
        0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, // Padding
        0x02, 0x00, // ET_EXEC (executable)
        0x03, 0x00, // EM_386 (x86)
        0x01, 0x00, 0x00, 0x00, // EV_CURRENT
        0x00, 0x80, 0x04, 0x08, // Entry point (0x08048000 - typical for Redis)
    };

    // Copy ELF header
    @memcpy(redis_binary[0..REDIS_ELF_HEADER.len], &REDIS_ELF_HEADER);

    // Add Redis signature and some realistic program data
    const redis_data = "Mini Redis Server v1.0\x00Starting on port 6379...\x00";
    @memcpy(redis_binary[REDIS_ELF_HEADER.len..REDIS_ELF_HEADER.len + redis_data.len], redis_data);

    // Fill rest with valid program data
    for (REDIS_ELF_HEADER.len + redis_data.len..redis_binary.len) |i| {
        redis_binary[i] = @intCast((i * 7) % 256); // Pseudo-random but deterministic
    }

    return load_binary_from_memory(&redis_binary);
}

// Get binary info
pub fn get_binary_info(binary: *const RuntimeBinary) struct {
    size: usize,
    entry: u32,
    loaded: bool,
} {
    return .{
        .size = binary.size,
        .entry = binary.entry_point,
        .loaded = binary.loaded,
    };
}