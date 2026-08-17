// mm.zig - Memory management subsystem

// Simple static bump allocator for kernel heap (no free coalescing)

pub const KERNEL_HEAP_SIZE: usize = 1024 * 1024; // 1 MiB
var kernel_heap: [KERNEL_HEAP_SIZE]u8 = undefined;
var heap_offset: usize = 0;

pub fn init_memory_manager(_: usize, _: usize) void {
    // Ignore provided physical addresses in this minimal build
    heap_offset = 0;
}

pub fn allocate(size: usize) ?[]u8 {
    const aligned = (size + 7) & ~@as(usize, 7);
    if (heap_offset + aligned > KERNEL_HEAP_SIZE) return null;
    const start = heap_offset;
    heap_offset += aligned;
    return kernel_heap[start .. start + size];
}

pub fn free(_: []u8) void {
    // No-op in bump allocator
}
