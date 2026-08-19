// Simple 64-bit Zig kernel with PVH support for direct QEMU boot
// Uses PVH ELF notes for QEMU -kernel flag on x86_64

const std = @import("std");

// PVH ELF note for QEMU x86_64 -kernel support
const XEN_ELFNOTE_PHYS32_ENTRY = 18;

// Simple approach: Export PVH note as raw bytes
export const pvh_note_hdr: [16]u8 linksection(".note.Xen") = .{
    // ELF note header (12 bytes)
    4, 0, 0, 0,        // namesz (4 bytes)
    4, 0, 0, 0,        // descsz (4 bytes)
    18, 0, 0, 0,       // type (XEN_ELFNOTE_PHYS32_ENTRY = 18)
    // Note name (4 bytes)
    'X', 'e', 'n', 0,
};

// Entry point address (will be patched by linker or bootloader)
export const pvh_note_entry: u32 linksection(".note.Xen") = 0x100000; // 1MB default

// VGA text mode constants
const VGA_WIDTH = 80;
const VGA_HEIGHT = 25;
const VGA_BUFFER = @as([*]volatile u16, @ptrFromInt(0xB8000));

// VGA colors
const VGA_COLOR_BLACK = 0;
const VGA_COLOR_WHITE = 15;
const VGA_COLOR_CYAN = 11;
const VGA_COLOR_YELLOW = 14;

// Simple VGA functions
fn vga_entry_color(fg: u8, bg: u8) u8 {
    return fg | (bg << 4);
}

fn vga_entry(char: u8, color: u8) u16 {
    return @as(u16, char) | (@as(u16, color) << 8);
}

fn print_string(str: []const u8) void {
    const color = vga_entry_color(VGA_COLOR_YELLOW, VGA_COLOR_BLACK);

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

// 64-bit PVH entry point
export fn _start() noreturn {
    // Set up a simple stack for 64-bit
    asm volatile (
        \\mov $0x7E00, %%rsp
    );

    main();

    // Infinite halt loop
    while (true) {
        asm volatile ("hlt");
    }
}

export fn main() void {
    clear_screen();
    print_string("Hello from 64-bit Zig Kernel with PVH!\n\nThis kernel boots directly with QEMU -kernel flag.\nRunning in 64-bit mode with PVH support!\n\nArch: x86_64-pvh\nKernel is running successfully.");
}