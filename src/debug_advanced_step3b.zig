// Debug Step 3b: Test FD table initialization issue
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

// Simplified FD table - smaller size
const MAX_FDS = 8;  // Much smaller than 64
const FileDescriptor = struct {
    is_open: bool = false,
    flags: u32 = 0,
};

var fd_table: [MAX_FDS]FileDescriptor = undefined;  // Don't initialize inline

fn init_fd_table() void {
    // Initialize all to closed first
    for (0..MAX_FDS) |i| {
        fd_table[i] = FileDescriptor{ .is_open = false, .flags = 0 };
    }

    // Then set up standard FDs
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

    print_string("DEBUG STEP 3b: Simplified FD table test\n");
    print_string("Before init_fd_table...\n");

    init_fd_table();

    print_string("After init_fd_table...\n");

    if (fd_table[1].is_open) {
        print_string("FD table: WORKING!\n");
    } else {
        print_string("FD table: FAILED!\n");
    }

    print_string("Status: SIMPLIFIED FD TEST COMPLETE\n");

    while (true) {
        asm volatile ("hlt");
    }
}

export fn halt_system(_: i32) noreturn {
    while (true) {
        asm volatile ("cli; hlt");
    }
}