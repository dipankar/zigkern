// Minimal multiboot kernel to test QEMU

const MULTIBOOT_MAGIC = 0x1BADB002;
const MULTIBOOT_FLAGS = 0x00000003;
const MULTIBOOT_CHECKSUM = -(MULTIBOOT_MAGIC + MULTIBOOT_FLAGS);

// Multiboot header
export const multiboot_header: [3]u32 linksection(".multiboot") = .{
    MULTIBOOT_MAGIC,
    MULTIBOOT_FLAGS,
    @as(u32, @bitCast(@as(i32, MULTIBOOT_CHECKSUM))),
};

export fn _start() callconv(.naked) noreturn {
    // Set up a simple stack
    asm volatile (
        \\mov $0x200000, %%esp
        \\call kernel_main
        \\cli
        \\hlt
    );
}

export fn kernel_main() noreturn {
    // Write "BOOT SUCCESS!" to VGA memory
    const vga = @as([*]volatile u16, @ptrFromInt(0xB8000));
    const message = "BOOT SUCCESS! Kernel is working!";

    for (message, 0..) |char, i| {
        vga[i] = (@as(u16, 0x0F) << 8) | char;
    }

    // Infinite loop
    while (true) {
        asm volatile ("hlt");
    }
}