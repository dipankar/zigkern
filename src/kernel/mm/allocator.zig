// allocator.zig - Advanced memory allocator with free list

const console = @import("../console.zig");

// Block header for free list management
// Note: Zig 0.16 does not allow pointers directly in packed structs, so we store
// them as usize values and convert via @ptrFromInt when needed.
const BlockHeader = extern struct {
    size: usize,
    is_free: bool,
    next_ptr: usize = 0,
    prev_ptr: usize = 0,
    magic: u32, // For corruption detection

    pub fn next(self: *BlockHeader) ?*BlockHeader {
        if (self.next_ptr == 0) return null;
        return @ptrFromInt(self.next_ptr);
    }

    pub fn prev(self: *BlockHeader) ?*BlockHeader {
        if (self.prev_ptr == 0) return null;
        return @ptrFromInt(self.prev_ptr);
    }

    pub fn setNext(self: *BlockHeader, ptr: ?*BlockHeader) void {
        self.next_ptr = if (ptr) |p| @intFromPtr(p) else 0;
    }

    pub fn setPrev(self: *BlockHeader, ptr: ?*BlockHeader) void {
        self.prev_ptr = if (ptr) |p| @intFromPtr(p) else 0;
    }
};

const MAGIC_NUMBER: u32 = 0xDEADBEEF;
const MIN_BLOCK_SIZE: usize = 32;
const HEAP_SIZE: usize = 2 * 1024 * 1024; // 2MB heap

// Heap memory
var heap_memory: [HEAP_SIZE]u8 align(16) = undefined;
var heap_initialized = false;
var free_list_head: ?*BlockHeader = null;
var total_allocations: usize = 0;
var total_frees: usize = 0;
var bytes_allocated: usize = 0;
var bytes_freed: usize = 0;

pub fn init_advanced_allocator() void {
    if (heap_initialized) return;

    console.print("    Initializing advanced allocator... ");

    // Initialize the entire heap as one large free block
    const initial_block = @as(*BlockHeader, @ptrCast(@alignCast(&heap_memory[0])));
    initial_block.size = HEAP_SIZE - @sizeOf(BlockHeader);
    initial_block.is_free = true;
    initial_block.setNext(null);
    initial_block.setPrev(null);
    initial_block.magic = MAGIC_NUMBER;

    free_list_head = initial_block;
    heap_initialized = true;

    console.print("2MB heap... ");
    console.println("OK");
}

pub fn allocate_advanced(size: usize) ?[]u8 {
    if (!heap_initialized) init_advanced_allocator();

    const aligned_size = align_size(size);
    const total_size = aligned_size + @sizeOf(BlockHeader);

    // Find a suitable free block
    var current = free_list_head;
    while (current) |block| {
        if (block.magic != MAGIC_NUMBER) {
            console.println("HEAP CORRUPTION DETECTED!");
            return null;
        }

        if (block.is_free and block.size >= total_size) {
            // Split block if it's much larger than needed
            if (block.size > total_size + MIN_BLOCK_SIZE + @sizeOf(BlockHeader)) {
                split_block(block, total_size);
            }

            // Mark block as used
            block.is_free = false;

            // Update statistics
            total_allocations += 1;
            bytes_allocated += aligned_size;

            // Return pointer to data (after header)
            const data_ptr = @as([*]u8, @ptrCast(block)) + @sizeOf(BlockHeader);
            return data_ptr[0..size];
        }

        current = block.next();
    }

    return null; // Out of memory
}

pub fn free_advanced(ptr: []u8) void {
    if (ptr.len == 0) return;

    // Get block header
    const data_ptr = ptr.ptr;
    const header_ptr = data_ptr - @sizeOf(BlockHeader);
    const block = @as(*BlockHeader, @ptrCast(@alignCast(header_ptr)));

    if (block.magic != MAGIC_NUMBER) {
        console.println("INVALID FREE: Block header corrupted!");
        return;
    }

    if (block.is_free) {
        console.println("DOUBLE FREE DETECTED!");
        return;
    }

    // Mark as free
    block.is_free = true;

    // Update statistics
    total_frees += 1;
    bytes_freed += ptr.len;

    // Coalesce with adjacent free blocks
    coalesce_blocks(block);
}

fn split_block(block: *BlockHeader, size: usize) void {
    const new_block_ptr = @as([*]u8, @ptrCast(block)) + @sizeOf(BlockHeader) + size;
    const new_block = @as(*BlockHeader, @ptrCast(@alignCast(new_block_ptr)));

    new_block.size = block.size - size - @sizeOf(BlockHeader);
    new_block.is_free = true;
    new_block.setNext(block.next());
    new_block.setPrev(block);
    new_block.magic = MAGIC_NUMBER;

    if (block.next()) |next| {
        next.setPrev(new_block);
    }

    block.setNext(new_block);
    block.size = size;
}

fn coalesce_blocks(block: *BlockHeader) void {
    // Coalesce with next block
    if (block.next()) |next| {
        if (next.is_free and blocks_adjacent(block, next)) {
            block.size += next.size + @sizeOf(BlockHeader);
            block.setNext(next.next());
            if (next.next()) |next_next| {
                next_next.setPrev(block);
            }
        }
    }

    // Coalesce with previous block
    if (block.prev()) |prev| {
        if (prev.is_free and blocks_adjacent(prev, block)) {
            prev.size += block.size + @sizeOf(BlockHeader);
            prev.setNext(block.next());
            if (block.next()) |next| {
                next.setPrev(prev);
            }
        }
    }
}

fn blocks_adjacent(first: *BlockHeader, second: *BlockHeader) bool {
    const first_end = @as([*]u8, @ptrCast(first)) + @sizeOf(BlockHeader) + first.size;
    const second_start = @as([*]u8, @ptrCast(second));
    return first_end == second_start;
}

fn align_size(size: usize) usize {
    return (size + 7) & ~@as(usize, 7); // 8-byte alignment
}

pub fn get_allocator_stats() AllocatorStats {
    var free_blocks: usize = 0;
    var free_bytes: usize = 0;
    var used_blocks: usize = 0;
    var used_bytes: usize = 0;

    var current = free_list_head;
    while (current) |block| {
        if (block.is_free) {
            free_blocks += 1;
            free_bytes += block.size;
        } else {
            used_blocks += 1;
            used_bytes += block.size;
        }
        current = block.next();
    }

    return AllocatorStats{
        .total_heap = HEAP_SIZE,
        .free_blocks = free_blocks,
        .free_bytes = free_bytes,
        .used_blocks = used_blocks,
        .used_bytes = used_bytes,
        .total_allocations = total_allocations,
        .total_frees = total_frees,
        .bytes_allocated = bytes_allocated,
        .bytes_freed = bytes_freed,
    };
}

pub const AllocatorStats = struct {
    total_heap: usize,
    free_blocks: usize,
    free_bytes: usize,
    used_blocks: usize,
    used_bytes: usize,
    total_allocations: usize,
    total_frees: usize,
    bytes_allocated: usize,
    bytes_freed: usize,
};