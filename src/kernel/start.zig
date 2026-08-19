const kernel = @import("kernel.zig");
const limine = @import("limine.zig");

// Limine requests
var framebuffer_request: limine.FramebufferRequest = .{};
var memory_map_request: limine.MemoryMapRequest = .{};

// Kernel stack (64 KiB)
var stack_space: [64 * 1024]u8 = undefined;

// Limine entry point; set up a stack and run kernel
pub export fn _start() noreturn {
    const sp: usize = @intFromPtr(&stack_space) + stack_space.len;
    // Set RSP to our kernel stack
    asm volatile ("mov %[sp], %%rsp" :: [sp] "r" (sp));

    // Check if requests were successful
    if (framebuffer_request.response) |response| {
        _ = response; // Use response
    }
    if (memory_map_request.response) |response| {
        _ = response; // Use response
    }

    // Pass boot info to kernel (if needed, adapt kernel.main_with_boot_info)
    // For now, just call kernel.main()
    kernel.main();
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
