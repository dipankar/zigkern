// Debug Step 2: Add memory allocator
const std = @import("std");

// Multiboot constants
const MULTIBOOT_MAGIC = 0x1BADB002;
const MULTIBOOT_FLAGS = 0x00000003;
const MULTIBOOT_CHECKSUM = -(MULTIBOOT_MAGIC + MULTIBOOT_FLAGS);

export const multiboot_header: [3]u32 linksection(".multiboot") = .{
    MULTIBOOT_MAGIC,
    MULTIBOOT_FLAGS,
    @as(u32, @bitCast(@as(i32, MULTIBOOT_CHECKSUM))),
};

// Simple memory allocator - from advanced kernel
var heap_memory: [1024 * 1024]u8 align(8) = undefined; // 1MB heap
var heap_offset: usize = 0;

fn simple_alloc(size: usize) ?*anyopaque {
    const aligned_size = (size + 7) & ~@as(usize, 7);
    if (heap_offset + aligned_size > heap_memory.len) return null;

    const ptr = &heap_memory[heap_offset];
    heap_offset += aligned_size;
    return @ptrCast(ptr);
}

// VGA functions
fn clear_screen() void {
    const vga = @as([*]volatile u16, @ptrFromInt(0xB8000));
    var i: usize = 0;
    while (i < 80 * 25) : (i += 1) {
        vga[i] = (@as(u16, 0x0F) << 8) | ' ';
    }
}

var cursor_x: usize = 0;
var cursor_y: usize = 0;

fn print_string(str: []const u8) void {
    const vga = @as([*]volatile u16, @ptrFromInt(0xB8000));

    for (str) |char| {
        if (char == '\n') {
            cursor_x = 0;
            cursor_y += 1;
        } else {
            const index = cursor_y * 80 + cursor_x;
            if (index < 80 * 25) {
                vga[index] = (@as(u16, 0x0A) << 8) | char;
            }
            cursor_x += 1;
            if (cursor_x >= 80) {
                cursor_x = 0;
                cursor_y += 1;
            }
        }
        if (cursor_y >= 25) {
            cursor_y = 24;
        }
    }
}

export fn _start() callconv(.naked) noreturn {
    asm volatile (
        \\cli
        \\mov $0x200000, %%esp
        \\call kernel_main
        \\cli
        \\hlt_loop:
        \\hlt
        \\jmp hlt_loop
    );
}

export fn kernel_main() noreturn {
    clear_screen();

    print_string("DEBUG STEP 2: Memory allocator test\n");
    print_string("Testing 1MB heap allocation...\n");

    // Test memory allocation
    const test_alloc = simple_alloc(64);
    if (test_alloc != null) {
        print_string("Memory allocator: WORKING!\n");
    } else {
        print_string("Memory allocator: FAILED!\n");
    }

    print_string("Status: MEMORY TEST COMPLETE\n");

    while (true) {
        asm volatile ("hlt");
    }
}

export fn halt_system(_: i32) noreturn {
    while (true) {
        asm volatile ("cli; hlt");
    }
}