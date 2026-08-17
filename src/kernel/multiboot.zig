// multiboot.zig - Multiboot header for the kernel

const std = @import("std");

// Multiboot header
export const multiboot_header align(4) = struct {
    magic: u32 = 0x1BADB002,
    flags: u32 = 0,
    checksum: u32 = 0xE4214FBD, // 0x1BADB002 + 0 + checksum = 0 (mod 2^32)
    header_addr: u32 = 0,
    load_addr: u32 = 0,
    load_end_addr: u32 = 0,
    bss_end_addr: u32 = 0,
    entry_addr: u32 = 0,
    mode_type: u32 = 0,
    width: u32 = 0,
    height: u32 = 0,
    depth: u32 = 0,
}{};

// Entry point (provided by us, not Zig's default runtime)
export fn _start() callconv(.Naked) noreturn {
    // Call into root's kentry which calls kernel.main()
    @call(.never_inline, @import("root").kentry, .{});
    // Hang
    while (true) {
        asm volatile ("hlt");
    }
}
