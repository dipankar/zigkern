// system.zig - System control functions

const console = @import("console.zig");

// Halt the system with a status code
pub fn halt_system(status: i32) noreturn {
    console.printf("System halting with status: {}\n", .{status});

    // Disable interrupts
    asm volatile ("cli");

    // Halt the CPU
    while (true) {
        asm volatile ("hlt");
    }
}

// Panic function for kernel panics
pub fn panic(message: []const u8, _: ?*std.builtin.StackTrace, _: ?usize) noreturn {
    console.print("KERNEL PANIC: ");
    console.println(message);
    halt_system(-1);
}

// Initialize system
pub fn init() void {
    console.clear();
    console.println("ZigKern Unikernel Starting...");
}

const std = @import("std");