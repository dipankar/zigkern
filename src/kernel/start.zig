// start.zig - Stivale2 boot header + 64-bit entry

const kernel = @import("kernel.zig");

// Minimal Stivale2 header (anchor) as per spec: entry_point, stack, flags, tags
const Stivale2Header = extern struct {
    entry_point: u64 = 0, // 0 -> use ELF entry (_start via linker)
    stack: u64 = 0,       // we set RSP manually in _start
    flags: u64 = 0,
    tags: u64 = 0,        // no header tags
};

// Stivale2 header published in special section so Limine can find it
export var stivale2_header: Stivale2Header linksection(".stivale2hdr") = .{};

// Kernel stack (64 KiB)
var stack_space: [64 * 1024]u8 = undefined;

// Stivale2 entry point; set up a stack and run kernel
pub export fn _start(boot_info: *anyopaque) noreturn {
    const sp: usize = @intFromPtr(&stack_space) + stack_space.len;
    // Set RSP to our kernel stack
    asm volatile ("mov %[sp], %%rsp" :: [sp] "r" (sp));

    // Pass boot info to kernel
    kernel.main_with_boot_info(boot_info);
    // Halt forever after main returns
    while (true) {
        asm volatile ("hlt");
    }
}

// Alternative entry point for testing
pub export fn main() noreturn {
    kernel.main();
    while (true) {
        asm volatile ("hlt");
    }
}
