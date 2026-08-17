// mm.zig - Memory management subsystem interface

const std = @import("std");

// Memory manager structure
pub const MemoryManager = struct {
    kernel_base: usize,
    total_memory: usize,
    next_free: usize,

    pub fn init(self: *MemoryManager, kernel_base: usize, total_memory: usize) void;
    pub fn allocate(self: *MemoryManager, size: usize) ?[]u8;
    pub fn free(self: *MemoryManager, ptr: []u8) void;
};

// Global functions
pub fn init_memory_manager(kernel_base: usize, total_memory: usize) void;
pub fn allocate(size: usize) ?[]u8;
pub fn free(ptr: []u8) void;