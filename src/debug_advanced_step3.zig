// Debug Step 3: Add file descriptor table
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

// Memory allocator
var heap_memory: [1024 * 1024]u8 align(8) = undefined;
var heap_offset: usize = 0;

fn simple_alloc(size: usize) ?*anyopaque {
    const aligned_size = (size + 7) & ~@as(usize, 7);
    if (heap_offset + aligned_size > heap_memory.len) return null;

    const ptr = &heap_memory[heap_offset];
    heap_offset += aligned_size;
    return @ptrCast(ptr);
}

// File descriptor table from advanced kernel
const MAX_FDS = 64;
const FileDescriptor = struct {
    is_open: bool = false,
    file_type: FileType = .regular,
    flags: u32 = 0,
    offset: u64 = 0,
    data: ?[]u8 = null,

    const FileType = enum { regular, pipe_read, pipe_write, socket };
};

var fd_table: [MAX_FDS]FileDescriptor = [_]FileDescriptor{.{}} ** MAX_FDS;
var next_fd: u32 = 3;

fn init_fd_table() void {
    fd_table[0] = FileDescriptor{ .is_open = true, .flags = 0 }; // stdin
    fd_table[1] = FileDescriptor{ .is_open = true, .flags = 1 }; // stdout
    fd_table[2] = FileDescriptor{ .is_open = true, .flags = 1 }; // stderr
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

    print_string("DEBUG STEP 3: File descriptor table test\n");
    print_string("Initializing FD table...\n");

    init_fd_table();

    if (fd_table[0].is_open && fd_table[1].is_open && fd_table[2].is_open) {
        print_string("File descriptor table: WORKING!\n");
    } else {
        print_string("File descriptor table: FAILED!\n");
    }

    print_string("Status: FD TABLE TEST COMPLETE\n");

    while (true) {
        asm volatile ("hlt");
    }
}

export fn halt_system(_: i32) noreturn {
    while (true) {
        asm volatile ("cli; hlt");
    }
}