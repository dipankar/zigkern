// multiboot_start.zig - Multiboot-compatible kernel entry point

const kernel = @import("kernel.zig");

// Multiboot header constants
const MULTIBOOT_HEADER_MAGIC = 0x1BADB002;
const MULTIBOOT_HEADER_FLAGS = 0x00000000;
const MULTIBOOT_HEADER_CHECKSUM = -(MULTIBOOT_HEADER_MAGIC + MULTIBOOT_HEADER_FLAGS);

// Multiboot header - placed at start of text section
export const multiboot_header align(4) linksection(".text.boot") = [_]u32{
    MULTIBOOT_HEADER_MAGIC,
    MULTIBOOT_HEADER_FLAGS,
    @as(u32, @bitCast(@as(i32, MULTIBOOT_HEADER_CHECKSUM))),
};

// Stack for the kernel
var kernel_stack: [64 * 1024]u8 = undefined;

// Multiboot entry point
export fn _start() noreturn {
    // Set up the stack
    const stack_top = @intFromPtr(&kernel_stack) + kernel_stack.len;
    asm volatile (
        \\mov %[stack_top], %%rsp
        :
        : [stack_top] "r" (stack_top),
        : .{ .memory = true }
    );

    // Call main kernel
    kernel_main();
}

// Main kernel function
export fn kernel_main() noreturn {
    // Call the main kernel function
    kernel.main();

    // Halt forever
    while (true) {
        asm volatile ("hlt");
    }
}
