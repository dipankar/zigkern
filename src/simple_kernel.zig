// Simple Zig kernel for direct QEMU boot with -kernel flag
// No bootloaders, no complex setup - just works

const std = @import("std");

// Multiboot1 constants
const MULTIBOOT_MAGIC = 0x1BADB002;
const MULTIBOOT_FLAGS = 0x00000000;
const MULTIBOOT_CHECKSUM = -(MULTIBOOT_MAGIC + MULTIBOOT_FLAGS);

// Export the multiboot header in the special .multiboot section
export const multiboot_header: [3]u32 linksection(".multiboot") = .{
    MULTIBOOT_MAGIC,
    MULTIBOOT_FLAGS,
    @as(u32, @bitCast(@as(i32, MULTIBOOT_CHECKSUM))),
};

// VGA text mode constants
const VGA_WIDTH = 80;
const VGA_HEIGHT = 25;
const VGA_BUFFER = @as([*]volatile u16, @ptrFromInt(0xB8000));

// VGA colors
const VGA_COLOR_BLACK = 0;
const VGA_COLOR_WHITE = 15;
const VGA_COLOR_GREEN = 2;
const VGA_COLOR_RED = 4;

// Simple VGA functions
fn vga_entry_color(fg: u8, bg: u8) u8 {
    return fg | (bg << 4);
}

fn vga_entry(char: u8, color: u8) u16 {
    return @as(u16, char) | (@as(u16, color) << 8);
}

fn print_string(str: []const u8) void {
    const color = vga_entry_color(VGA_COLOR_GREEN, VGA_COLOR_BLACK);

    for (str, 0..) |char, i| {
        if (i >= VGA_WIDTH * VGA_HEIGHT) break;
        VGA_BUFFER[i] = vga_entry(@as(u8, char), color);
    }
}

fn clear_screen() void {
    const color = vga_entry_color(VGA_COLOR_WHITE, VGA_COLOR_BLACK);
    const blank = vga_entry(' ', color);

    for (0..VGA_WIDTH * VGA_HEIGHT) |i| {
        VGA_BUFFER[i] = blank;
    }
}

// Kernel entry point
export fn _start() noreturn {
    // Set up a simple stack
    asm volatile (
        \\mov $0x7E00, %%esp
    );

    main();

    // Infinite halt loop
    while (true) {
        asm volatile ("hlt");
    }
}

export fn main() void {
    clear_screen();
    print_string("Hello from Simple Zig Kernel!\n\nThis kernel boots directly with QEMU -kernel flag.\nNo bootloaders needed!\n\nKernel is running successfully.");
}