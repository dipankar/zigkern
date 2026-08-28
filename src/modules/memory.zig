// ZigKern Memory Management Module
// Implements buddy allocator system based on successful unikernel patterns

const std = @import("std");
const mod = @import("mod");
const log = std.log;

const PAGE_SIZE = 4096;
const MAX_ORDER = 11; // 4KB to 8MB pages (2^11 * 4KB = 8MB)
const MIN_HEAP_SIZE = 8 * 1024 * 1024; // 8MB minimum heap

pub const MemoryError = error{
    OutOfMemory,
    InvalidAlignment,
    InvalidSize,
    DoubleFree,
    CorruptedMetadata,
};

const PageFlags = packed struct {
    allocated: bool = false,
    reserved: bool = false,
    dma_capable: bool = false,
    zero_on_free: bool = false,
    redis_optimized: bool = false, // For Redis-specific allocations
    _padding: u3 = 0,
};

const Page = struct {
    order: u8,
    flags: PageFlags,
    next: ?*Page,
    prev: ?*Page,
    addr: usize,
    size: usize,

    pub fn buddy_addr(self: *const Page) usize {
        const block_size = PAGE_SIZE << self.order;
        return self.addr ^ block_size;
    }

    pub fn is_buddy_free(self: *const Page, allocator: *BuddyAllocator) bool {
        const buddy_address = self.buddy_addr();
        return allocator.is_page_free(buddy_address, self.order);
    }
};

pub const BuddyAllocator = struct {
    free_lists: [MAX_ORDER]?*Page,
    page_metadata: []Page,
    heap_start: usize,
    heap_size: usize,
    total_pages: usize,
    free_page_count: usize,
    allocator: std.mem.Allocator,

    // Redis-specific optimization pools
    redis_small_pool: ?*Page = null,  // 1KB blocks for small Redis objects
    redis_medium_pool: ?*Page = null, // 4KB blocks for medium Redis objects
    redis_large_pool: ?*Page = null,  // 64KB blocks for large Redis objects

    pub fn init(allocator: std.mem.Allocator, heap_start: usize, heap_size: usize) !BuddyAllocator {
        if (heap_size < MIN_HEAP_SIZE) {
            return MemoryError.InvalidSize;
        }

        const total_pages = heap_size / PAGE_SIZE;
        const page_metadata = try allocator.alloc(Page, total_pages);

        var buddy = BuddyAllocator{
            .free_lists = [_]?*Page{null} ** MAX_ORDER,
            .page_metadata = page_metadata,
            .heap_start = heap_start,
            .heap_size = heap_size,
            .total_pages = total_pages,
            .free_page_count = total_pages,
            .allocator = allocator,
        };

        try buddy.init_pages();
        buddy.coalesce_initial_memory();

        log.info("Buddy allocator initialized: {} pages ({} MB)", .{ total_pages, heap_size / (1024 * 1024) });
        return buddy;
    }

    fn init_pages(self: *BuddyAllocator) !void {
        for (self.page_metadata, 0..) |*page, i| {
            page.* = Page{
                .order = 0,
                .flags = PageFlags{},
                .next = null,
                .prev = null,
                .addr = self.heap_start + i * PAGE_SIZE,
                .size = PAGE_SIZE,
            };
        }
    }

    fn coalesce_initial_memory(self: *BuddyAllocator) void {
        // Start with all memory as individual pages, then coalesce
        for (self.page_metadata) |*page| {
            self.add_to_free_list(page, 0);
        }

        // Coalesce adjacent pages into larger blocks
        var order: u8 = 0;
        while (order < MAX_ORDER - 1) : (order += 1) {
            self.coalesce_order(order);
        }
    }

    fn coalesce_order(self: *BuddyAllocator, order: u8) void {
        var current = self.free_lists[order];
        while (current) |page| {
            const next = page.next;

            if (page.is_buddy_free(self)) {
                const buddy_addr = page.buddy_addr();
                if (self.find_and_remove_page(buddy_addr, order)) |buddy| {
                    // Coalesce pages
                    const new_page = if (page.addr < buddy.addr) page else buddy;
                    const old_page = if (page.addr < buddy.addr) buddy else page;

                    self.remove_from_free_list(new_page, order);
                    self.remove_from_free_list(old_page, order);

                    new_page.order = order + 1;
                    new_page.size = PAGE_SIZE << (order + 1);
                    self.add_to_free_list(new_page, order + 1);

                    current = next;
                    continue;
                }
            }

            current = next;
        }
    }

    pub fn alloc_pages(self: *BuddyAllocator, order: u8) MemoryError!*Page {
        if (order >= MAX_ORDER) {
            return MemoryError.InvalidSize;
        }

        // Try to find a free block of the requested order
        if (self.free_lists[order]) |page| {
            self.remove_from_free_list(page, order);
            page.flags.allocated = true;
            self.free_page_count -= (@as(usize, 1) << order);
            return page;
        }

        // Split a larger block
        var split_order = order + 1;
        while (split_order < MAX_ORDER) : (split_order += 1) {
            if (self.free_lists[split_order]) |page| {
                return self.split_page(page, split_order, order);
            }
        }

        return MemoryError.OutOfMemory;
    }

    fn split_page(self: *BuddyAllocator, page: *Page, current_order: u8, target_order: u8) MemoryError!*Page {
        if (current_order == target_order) {
            self.remove_from_free_list(page, current_order);
            page.flags.allocated = true;
            self.free_page_count -= (@as(usize, 1) << target_order);
            return page;
        }

        // Split the page
        self.remove_from_free_list(page, current_order);

        const new_order = current_order - 1;
        const buddy_addr = page.addr + (PAGE_SIZE << new_order);
        const buddy_page = self.get_page_metadata(buddy_addr);

        // Set up buddy page
        buddy_page.order = new_order;
        buddy_page.size = PAGE_SIZE << new_order;
        buddy_page.addr = buddy_addr;
        buddy_page.flags = PageFlags{};

        // Update original page
        page.order = new_order;
        page.size = PAGE_SIZE << new_order;

        // Add buddy to free list
        self.add_to_free_list(buddy_page, new_order);

        // Continue splitting if needed
        return self.split_page(page, new_order, target_order);
    }

    pub fn free_pages(self: *BuddyAllocator, page: *Page) void {
        if (!page.flags.allocated) {
            log.warn("Double free detected at address 0x{x}", .{page.addr});
            return;
        }

        page.flags.allocated = false;
        self.free_page_count += (@as(usize, 1) << page.order);

        // Try to coalesce with buddy
        while (page.order < MAX_ORDER - 1) {
            if (page.is_buddy_free(self)) {
                const buddy_addr = page.buddy_addr();
                if (self.find_and_remove_page(buddy_addr, page.order)) |buddy| {
                    // Coalesce
                    const new_page = if (page.addr < buddy.addr) page else buddy;
                    new_page.order += 1;
                    new_page.size <<= 1;
                    page = new_page;
                    continue;
                }
            }
            break;
        }

        self.add_to_free_list(page, page.order);
    }

    // Redis-specific allocation optimizations
    pub fn alloc_redis_buffer(self: *BuddyAllocator, size: usize) MemoryError![]u8 {
        const order = self.size_to_order(size);
        const page = try self.alloc_pages(order);
        page.flags.redis_optimized = true;

        return @as([*]u8, @ptrFromInt(page.addr))[0..page.size];
    }

    pub fn alloc_redis_small(self: *BuddyAllocator) MemoryError![]u8 {
        // Optimized for Redis small objects (1KB)
        if (self.redis_small_pool) |pool| {
            // Use pre-allocated pool
            self.redis_small_pool = pool.next;
            return @as([*]u8, @ptrFromInt(pool.addr))[0..1024];
        }

        return self.alloc_redis_buffer(1024);
    }

    pub fn alloc_redis_medium(self: *BuddyAllocator) MemoryError![]u8 {
        // Optimized for Redis medium objects (4KB)
        const page = try self.alloc_pages(0); // 4KB page
        page.flags.redis_optimized = true;
        return @as([*]u8, @ptrFromInt(page.addr))[0..PAGE_SIZE];
    }

    pub fn alloc_redis_large(self: *BuddyAllocator) MemoryError![]u8 {
        // Optimized for Redis large objects (64KB)
        const page = try self.alloc_pages(4); // 64KB (16 pages)
        page.flags.redis_optimized = true;
        return @as([*]u8, @ptrFromInt(page.addr))[0..(64 * 1024)];
    }

    // Helper functions
    fn add_to_free_list(self: *BuddyAllocator, page: *Page, order: u8) void {
        page.next = self.free_lists[order];
        page.prev = null;
        if (self.free_lists[order]) |head| {
            head.prev = page;
        }
        self.free_lists[order] = page;
    }

    fn remove_from_free_list(self: *BuddyAllocator, page: *Page, order: u8) void {
        if (page.prev) |prev| {
            prev.next = page.next;
        } else {
            self.free_lists[order] = page.next;
        }

        if (page.next) |next| {
            next.prev = page.prev;
        }

        page.next = null;
        page.prev = null;
    }

    fn find_and_remove_page(self: *BuddyAllocator, addr: usize, order: u8) ?*Page {
        var current = self.free_lists[order];
        while (current) |page| {
            if (page.addr == addr) {
                self.remove_from_free_list(page, order);
                return page;
            }
            current = page.next;
        }
        return null;
    }

    fn get_page_metadata(self: *BuddyAllocator, addr: usize) *Page {
        const page_index = (addr - self.heap_start) / PAGE_SIZE;
        return &self.page_metadata[page_index];
    }

    fn is_page_free(self: *BuddyAllocator, addr: usize, order: u8) bool {
        const page = self.get_page_metadata(addr);
        return !page.flags.allocated and page.order == order;
    }

    fn size_to_order(self: *BuddyAllocator, size: usize) u8 {
        _ = self;
        var order: u8 = 0;
        var block_size = PAGE_SIZE;

        while (block_size < size and order < MAX_ORDER - 1) {
            block_size <<= 1;
            order += 1;
        }

        return order;
    }

    pub fn get_stats(self: *const BuddyAllocator) MemoryStats {
        var free_blocks: [MAX_ORDER]usize = [_]usize{0} ** MAX_ORDER;

        for (0..MAX_ORDER) |order| {
            var count: usize = 0;
            var current = self.free_lists[order];
            while (current) |page| {
                count += 1;
                current = page.next;
            }
            free_blocks[order] = count;
        }

        return MemoryStats{
            .total_pages = self.total_pages,
            .free_pages = self.free_page_count,
            .allocated_pages = self.total_pages - self.free_page_count,
            .free_blocks = free_blocks,
            .heap_size_mb = self.heap_size / (1024 * 1024),
            .fragmentation_ratio = @as(f32, @floatFromInt(self.free_page_count)) / @as(f32, @floatFromInt(self.total_pages)),
        };
    }
};

pub const MemoryStats = struct {
    total_pages: usize,
    free_pages: usize,
    allocated_pages: usize,
    free_blocks: [MAX_ORDER]usize,
    heap_size_mb: usize,
    fragmentation_ratio: f32,
};

// Global allocator instance
var global_allocator: ?BuddyAllocator = null;

pub fn get_global_allocator() *BuddyAllocator {
    return &global_allocator.?;
}

// Module implementation
fn init() mod.ModuleError!void {
    const heap_start = @intFromPtr(&heap_memory[0]);
    const heap_size = heap_memory.len;

    global_allocator = BuddyAllocator.init(
        std.heap.page_allocator,
        heap_start,
        heap_size,
    ) catch |err| switch (err) {
        MemoryError.OutOfMemory => return mod.ModuleError.InitializationFailed,
        MemoryError.InvalidSize => return mod.ModuleError.InitializationFailed,
        else => return mod.ModuleError.InitializationFailed,
    };

    log.info("Memory module initialized with buddy allocator");
}

fn deinit() void {
    if (global_allocator) |*allocator| {
        allocator.allocator.free(allocator.page_metadata);
        global_allocator = null;
    }
    log.info("Memory module deinitialized");
}

// Static heap memory (will be replaced with proper memory detection)
var heap_memory: [8 * 1024 * 1024]u8 align(PAGE_SIZE) = undefined;

pub fn create_module() mod.ZigKernModule {
    return mod.ZigKernModule{
        .api = mod.ModuleAPI{
            .name = "memory",
            .version = "1.0.0",
            .description = "ZigKern memory management with buddy allocator",
            .dependencies = &[_][]const u8{},
            .init = init,
            .deinit = deinit,
            .provides_memory = true,
        },
    };
}