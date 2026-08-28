// memory.zig - Basic memory management for unikernel

const std = @import("std");
const console = @import("console.zig");

// Memory layout constants
const KERNEL_HEAP_START = 0x100000;  // 1MB
const KERNEL_HEAP_SIZE = 16 * 1024 * 1024;  // 16MB heap
const PAGE_SIZE = 4096;

// Simple memory block header
const BlockHeader = packed struct {
    size: u32,
    is_free: bool,
    magic: u32,  // For corruption detection

    const MAGIC_VALUE: u32 = 0xDEADBEEF;

    fn is_valid(self: *BlockHeader) bool {
        return self.magic == MAGIC_VALUE;
    }
};

// Global allocator state
var heap_start: [*]u8 = undefined;
var heap_end: [*]u8 = undefined;
var initialized: bool = false;
var total_allocated: usize = 0;
var allocation_count: usize = 0;

// Statistics for debugging
pub const MemoryStats = struct {
    total_heap_size: usize,
    total_allocated: usize,
    allocation_count: usize,
    free_blocks: usize,
    largest_free_block: usize,
};

// Initialize the memory allocator
pub fn init() !void {
    if (initialized) return;

    // Set up heap boundaries
    heap_start = @ptrFromInt(KERNEL_HEAP_START);
    heap_end = @ptrFromInt(KERNEL_HEAP_START + KERNEL_HEAP_SIZE);

    // Initialize first free block covering entire heap
    const first_block = @as(*BlockHeader, @ptrCast(@alignCast(heap_start)));
    first_block.* = BlockHeader{
        .size = @intCast(KERNEL_HEAP_SIZE - @sizeOf(BlockHeader)),
        .is_free = true,
        .magic = BlockHeader.MAGIC_VALUE,
    };

    initialized = true;
    console.println("Memory allocator initialized");
    console.print("Heap range: ");
    console.print_hex(@intFromPtr(heap_start));
    console.print(" - ");
    console.print_hex(@intFromPtr(heap_end));
    console.println("");
}

// Allocate memory
pub fn alloc(size: usize) ?*anyopaque {
    if (!initialized) {
        init() catch return null;
    }

    if (size == 0) return null;

    // Align size to 8 bytes
    const aligned_size = (size + 7) & ~@as(usize, 7);

    // Find a suitable free block
    var current = @as(*BlockHeader, @ptrCast(@alignCast(heap_start)));

    while (@intFromPtr(current) < @intFromPtr(heap_end)) {
        if (!current.is_valid()) {
            console.println("Memory corruption detected!");
            return null;
        }

        if (current.is_free and current.size >= aligned_size) {
            // Found a suitable block
            if (current.size >= aligned_size + @sizeOf(BlockHeader) + 8) {
                // Split the block if it's large enough
                split_block(current, aligned_size);
            }

            current.is_free = false;
            total_allocated += aligned_size;
            allocation_count += 1;

            // Return pointer after the header
            const data_ptr = @as([*]u8, @ptrCast(current)) + @sizeOf(BlockHeader);
            return @ptrCast(data_ptr);
        }

        // Move to next block
        const next_addr = @intFromPtr(current) + @sizeOf(BlockHeader) + current.size;
        if (next_addr >= @intFromPtr(heap_end)) break;
        current = @as(*BlockHeader, @ptrFromInt(next_addr));
    }

    return null; // Out of memory
}

// Free memory
pub fn free(ptr: *anyopaque) void {
    if (!initialized) return;

    // Get the block header
    const data_ptr = @as([*]u8, @ptrCast(ptr));
    const header = @as(*BlockHeader, @ptrCast(@alignCast(data_ptr - @sizeOf(BlockHeader))));

    if (!header.is_valid()) {
        console.println("Attempted to free invalid memory block!");
        return;
    }

    if (header.is_free) {
        console.println("Double free detected!");
        return;
    }

    header.is_free = true;
    total_allocated -= header.size;
    allocation_count -= 1;

    // Coalesce with neighboring free blocks
    coalesce_free_blocks();
}

// Split a block if it's large enough
fn split_block(block: *BlockHeader, needed_size: usize) void {
    const remaining_size = block.size - needed_size - @sizeOf(BlockHeader);
    if (remaining_size < 8) return; // Not worth splitting

    // Create new block header for the remaining space
    const new_block_addr = @intFromPtr(block) + @sizeOf(BlockHeader) + needed_size;
    const new_block = @as(*BlockHeader, @ptrFromInt(new_block_addr));

    new_block.* = BlockHeader{
        .size = @intCast(remaining_size),
        .is_free = true,
        .magic = BlockHeader.MAGIC_VALUE,
    };

    // Update original block size
    block.size = @intCast(needed_size);
}

// Coalesce adjacent free blocks
fn coalesce_free_blocks() void {
    var current = @as(*BlockHeader, @ptrCast(@alignCast(heap_start)));

    while (@intFromPtr(current) < @intFromPtr(heap_end)) {
        if (!current.is_valid()) break;

        if (current.is_free) {
            // Check if next block is also free
            const next_addr = @intFromPtr(current) + @sizeOf(BlockHeader) + current.size;
            if (next_addr < @intFromPtr(heap_end)) {
                const next_block = @as(*BlockHeader, @ptrFromInt(next_addr));
                if (next_block.is_valid() and next_block.is_free) {
                    // Merge blocks
                    current.size += @sizeOf(BlockHeader) + next_block.size;
                    continue; // Check again from current position
                }
            }
        }

        // Move to next block
        const next_addr = @intFromPtr(current) + @sizeOf(BlockHeader) + current.size;
        if (next_addr >= @intFromPtr(heap_end)) break;
        current = @as(*BlockHeader, @ptrFromInt(next_addr));
    }
}

// Get memory statistics
pub fn get_stats() MemoryStats {
    if (!initialized) {
        return MemoryStats{
            .total_heap_size = 0,
            .total_allocated = 0,
            .allocation_count = 0,
            .free_blocks = 0,
            .largest_free_block = 0,
        };
    }

    var free_blocks: usize = 0;
    var largest_free: usize = 0;

    var current = @as(*BlockHeader, @ptrCast(@alignCast(heap_start)));
    while (@intFromPtr(current) < @intFromPtr(heap_end)) {
        if (!current.is_valid()) break;

        if (current.is_free) {
            free_blocks += 1;
            if (current.size > largest_free) {
                largest_free = current.size;
            }
        }

        const next_addr = @intFromPtr(current) + @sizeOf(BlockHeader) + current.size;
        if (next_addr >= @intFromPtr(heap_end)) break;
        current = @as(*BlockHeader, @ptrFromInt(next_addr));
    }

    return MemoryStats{
        .total_heap_size = KERNEL_HEAP_SIZE,
        .total_allocated = total_allocated,
        .allocation_count = allocation_count,
        .free_blocks = free_blocks,
        .largest_free_block = largest_free,
    };
}

// Print memory statistics for debugging
pub fn print_stats() void {
    const stats = get_stats();
    console.println("\n=== Memory Statistics ===");
    console.print("Total heap size: ");
    console.print_number(stats.total_heap_size);
    console.println(" bytes");

    console.print("Allocated: ");
    console.print_number(stats.total_allocated);
    console.println(" bytes");

    console.print("Active allocations: ");
    console.print_number(stats.allocation_count);
    console.println("");

    console.print("Free blocks: ");
    console.print_number(stats.free_blocks);
    console.println("");

    console.print("Largest free block: ");
    console.print_number(stats.largest_free_block);
    console.println(" bytes");

    const used_percent = (stats.total_allocated * 100) / stats.total_heap_size;
    console.print("Usage: ");
    console.print_number(used_percent);
    console.println("%");
    console.println("=========================\n");
}

// Simple allocator interface for use with syscalls
pub export fn kernel_malloc(size: usize) ?*anyopaque {
    return alloc(size);
}

pub export fn kernel_free(ptr: *anyopaque) void {
    free(ptr);
}

// Memory validation for syscalls
pub fn is_valid_user_pointer(addr: usize, size: usize) bool {
    // For now, just check it's not in kernel space
    // In a real kernel, this would check page tables
    const end_addr = addr + size;

    // Reject null pointers
    if (addr == 0) return false;

    // Reject kernel heap area
    if (addr >= KERNEL_HEAP_START and addr < KERNEL_HEAP_START + KERNEL_HEAP_SIZE) {
        return false;
    }

    // Reject wraparound
    if (end_addr < addr) return false;

    // For now, allow everything else (userspace simulation)
    return true;
}