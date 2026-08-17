// kernel.zig - Main kernel entry point

const mm = @import("mm/mm.zig");
const sched = @import("sched/sched.zig");
const syscalls = @import("syscalls/syscalls.zig");
const drivers = @import("drivers/drivers.zig");

// Kernel main function
pub fn main() void {
    main_with_boot_info(null);
}

// Kernel main function with boot_info
pub fn main_with_boot_info(boot_info: ?*anyopaque) void {
    // Initialize kernel subsystems
    init_kernel(boot_info);
    
    // Print a banner via syscall write
    const banner = "ZigKern: Hello from kernel!\n";
    _ = syscalls.syscall(@intFromEnum(syscalls.SyscallNumber.write), @intFromPtr(banner), banner.len, 0, 0);

    // Enter main kernel loop
    kernel_loop();
}

// A simple test thread function
fn test_thread() void {
    // Test system call
    const message = "Hello from system call!\n";
    _ = syscalls.syscall(@intFromEnum(syscalls.SyscallNumber.write), @intFromPtr(message), message.len, 0, 0);
    
    // Yield to other threads
    _ = syscalls.syscall(@intFromEnum(syscalls.SyscallNumber.yield), 0, 0, 0, 0);
}

// Initialize all kernel subsystems
fn init_kernel(boot_info: ?*anyopaque) void {
    // TODO: Initialize hardware abstraction layer
    // Initialize memory manager
    mm.init_memory_manager(0x100000, 0x1000000); // 16MB starting at 1MB
    
    // Test memory allocation
    if (mm.allocate(1024)) |memory| {
        mm.free(memory);
    } else {
        // Handle error
    }
    
    // Initialize scheduler
    sched.init_scheduler({});
    
    // Initialize system call interface
    syscalls.init_syscalls();
    
    // Initialize driver manager
    drivers.init_driver_manager();
    
    // Register console device
    const console = drivers.create_console_device();
    if (drivers.register_device(console)) |_| {
        // Success
    } else |_| {
        // Handle error
    }
    
    // Initialize all devices
    drivers.init_all_devices();
    
    // Create a test thread
    if (sched.create_thread(&test_thread, 4096)) |_| {
        // Success
    } else |_| {
        // Handle error
    }
    
    // If we have boot info, we could parse it here for things like framebuffer info
    _ = boot_info; // Not used yet
}

// Main kernel loop
fn kernel_loop() void {
    // Start the scheduler
    sched.yield();
    
    // TODO: Implement proper scheduler loop
    // For now, just halt the CPU
    while (true) {
        // Halt CPU until interrupt
        asm volatile ("hlt");
    }
}
