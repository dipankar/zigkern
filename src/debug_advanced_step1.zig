// Debug Step 1: Simple kernel with just multiboot header from advanced kernel
const std = @import("std");

// Multiboot constants - exactly like advanced kernel
const MULTIBOOT_MAGIC = 0x1BADB002;
const MULTIBOOT_FLAGS = 0x00000003;
const MULTIBOOT_CHECKSUM = -(MULTIBOOT_MAGIC + MULTIBOOT_FLAGS);

export const multiboot_header: [3]u32 linksection(".multiboot") = .{
    MULTIBOOT_MAGIC,
    MULTIBOOT_FLAGS,
    @as(u32, @bitCast(@as(i32, MULTIBOOT_CHECKSUM))),
};

// Simple VGA functions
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
                vga[index] = (@as(u16, 0x0A) << 8) | char; // Green text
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

// Assembly startup - exactly like advanced kernel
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

// Main kernel entry
export fn kernel_main() noreturn {
    clear_screen();

    print_string("DEBUG STEP 1: Basic boot test\n");
    print_string("If you see this, multiboot header is OK\n");
    print_string("Architecture: x86 (32-bit)\n");
    print_string("Status: BASIC BOOT WORKING!\n");

    while (true) {
        asm volatile ("hlt");
    }
}

export fn halt_system(_: i32) noreturn {
    while (true) {
        asm volatile ("cli; hlt");
    }
}