// kernel.zig - Main kernel entry point

const mm = @import("mm/mm.zig");
const sched = @import("sched/sched.zig");
const syscalls = @import("syscalls/syscalls.zig");
const drivers = @import("drivers/drivers.zig");
const console = @import("console.zig");
const gdt = @import("arch/x86/gdt.zig");
const idt = @import("arch/x86/idt.zig");
const keyboard = @import("drivers/keyboard.zig");
const advanced_mm = @import("mm/allocator.zig");
const vfs = @import("fs/vfs.zig");

// Kernel main function
pub fn main() void {
    main_with_boot_info(null);
}

// Kernel main function with boot_info
pub fn main_with_boot_info(boot_info: ?*anyopaque) void {
    // Clear screen and show boot message
    console.clear();
    console.println("=== ZigKern v0.1 ===");
    console.println("Initializing kernel subsystems...");

    // Initialize kernel subsystems
    init_kernel(boot_info);

    console.println("Kernel initialization complete!");
    console.println("Testing subsystems...");

    // Test memory allocation
    test_memory();

    // Test threading
    test_threading();

    // Test advanced features
    test_advanced_memory();
    test_file_system();
    test_system_calls();

    console.println("All tests completed. Kernel ready!");
    console.println("Keyboard input enabled - try typing!");

    // Enter main kernel loop
    kernel_loop();
}

// Test memory allocation
fn test_memory() void {
    console.print("  Memory test: ");

    // Show initial memory stats
    var stats = mm.get_stats();
    console.print("Heap: ");
    console.print_number(stats.total_heap / 1024);
    console.print("KB total, ");
    console.print_number(stats.used_heap);
    console.println(" bytes used");

    // Test allocation
    if (mm.allocate(1024)) |memory| {
        console.print("    Allocated 1KB at 0x");
        console.print_hex(@intFromPtr(memory.ptr));

        // Test different sizes
        if (mm.allocate(256)) |small_mem| {
            console.print(", 256B at 0x");
            console.print_hex(@intFromPtr(small_mem.ptr));
            mm.free(small_mem);
        }

        mm.free(memory);
        console.println(" - OK");

        // Show final memory stats
        stats = mm.get_stats();
        console.print("    Final: ");
        console.print_number(stats.allocations);
        console.print(" allocations, ");
        console.print_number(stats.used_heap);
        console.println(" bytes used");
    } else {
        console.println("FAILED - Out of memory");
    }
}

// Test threading system
fn test_threading() void {
    console.print("  Threading test: ");

    // Create first test thread
    if (sched.create_thread(&test_thread, 4096)) |_| {
        console.print("Created thread 1, ");

        // Create second test thread
        if (sched.create_thread(&test_thread2, 4096)) |_| {
            console.println("Created thread 2 - OK");
        } else |err| {
            console.print("Thread 2 FAILED - ");
            switch (err) {
                error.OutOfSpace => console.println("Out of thread slots"),
                error.OutOfMemory => console.println("Out of memory"),
                else => console.println("Unknown error"),
            }
        }
    } else |err| {
        console.print("FAILED - ");
        switch (err) {
            error.OutOfSpace => console.println("Out of thread slots"),
            error.OutOfMemory => console.println("Out of memory"),
            else => console.println("Unknown error"),
        }
    }
}

// A simple test thread function
fn test_thread() void {
    console.println("    Thread 1: Starting");
    console.println("    Thread 1: Yielding...");
    sched.yield();
    console.println("    Thread 1: Resumed and exiting");
}

// Second test thread function
fn test_thread2() void {
    console.println("    Thread 2: Starting");
    console.println("    Thread 2: Yielding...");
    sched.yield();
    console.println("    Thread 2: Resumed and exiting");
}

// Test advanced memory allocator
fn test_advanced_memory() void {
    console.print("  Advanced memory test: ");

    // Test allocation and free
    if (advanced_mm.allocate_advanced(1024)) |mem1| {
        if (advanced_mm.allocate_advanced(512)) |mem2| {
            console.print("Allocated 1KB+512B, ");

            // Free first block
            advanced_mm.free_advanced(mem1);

            // Allocate again to test coalescing
            if (advanced_mm.allocate_advanced(256)) |mem3| {
                console.print("reallocated 256B - ");

                // Show stats
                const stats = advanced_mm.get_allocator_stats();
                console.print_number(stats.total_allocations);
                console.print(" allocs, ");
                console.print_number(stats.free_blocks);
                console.println(" free blocks - OK");

                advanced_mm.free_advanced(mem2);
                advanced_mm.free_advanced(mem3);
            } else {
                console.println("FAILED - Reallocation failed");
            }
        } else {
            console.println("FAILED - Second allocation failed");
        }
    } else {
        console.println("FAILED - First allocation failed");
    }
}

// Test file system
fn test_file_system() void {
    console.print("  File system test: ");

    // List root directory
    if (vfs.list_directory("/")) |entries| {
        console.print("Root has ");
        console.print_number(entries.len);
        console.print(" entries, ");

        // Try to open and read a file
        const fd = vfs.open("/hello.txt", vfs.FileMode{ .read = true });
        if (fd != null and fd.? != 0xFFFFFFFF) {
            var buffer: [128]u8 = undefined;
            const bytes_read = vfs.read(fd.?, buffer[0..]);
            console.print("read ");
            console.print_number(bytes_read);
            console.print(" bytes - OK");

            _ = vfs.close(fd.?);
        } else {
            console.print("file open failed - ");
        }

        // Show VFS stats
        const stats = vfs.get_vfs_stats();
        console.print(" (");
        console.print_number(stats.total_files);
        console.print(" files, ");
        console.print_number(stats.total_directories);
        console.println(" dirs)");
    } else {
        console.println("FAILED - Could not list root directory");
    }
}

// Test system calls
fn test_system_calls() void {
    console.print("  System call test: ");

    // Test getpid syscall
    const pid = syscalls.syscall(@intFromEnum(syscalls.SyscallNumber.getpid), 0, 0, 0, 0);
    console.print("PID=");
    console.print_number(pid);

    // Test get_time syscall
    const time = syscalls.syscall(@intFromEnum(syscalls.SyscallNumber.get_time), 0, 0, 0, 0);
    console.print(", Time=");
    console.print_number(time);

    // Test get_stats syscall (memory stats)
    const mem_stats = syscalls.syscall(@intFromEnum(syscalls.SyscallNumber.get_stats), 1, 0, 0, 0);
    console.print(", FreeMem=");
    console.print_number(mem_stats / 1024);
    console.println("KB - OK");
}

// Initialize all kernel subsystems
fn init_kernel(boot_info: ?*anyopaque) void {
    // Initialize GDT (Global Descriptor Table)
    gdt.init_gdt();

    // Initialize IDT (Interrupt Descriptor Table)
    idt.init_idt();

    // Initialize PIC (Programmable Interrupt Controller)
    idt.init_pic();

    // Initialize memory manager
    console.print("  Memory manager... ");
    mm.init_memory_manager(0x100000, 0x1000000); // 16MB starting at 1MB
    console.println("OK");

    // Initialize advanced allocator
    advanced_mm.init_advanced_allocator();

    // Initialize scheduler
    console.print("  Scheduler... ");
    sched.init_scheduler({});
    console.println("OK");

    // Initialize system call interface
    console.print("  System calls... ");
    syscalls.init_syscalls();
    console.println("OK");

    // Initialize driver manager
    console.print("  Driver manager... ");
    drivers.init_driver_manager();
    console.println("OK");

    // Initialize keyboard driver
    keyboard.init_keyboard();

    // Initialize virtual file system
    vfs.init_vfs();

    // Register console device
    console.print("  Console device... ");
    const console_dev = drivers.create_console_device();
    if (drivers.register_device(console_dev)) |_| {
        console.println("OK");
    } else |_| {
        console.println("FAILED");
    }

    // Initialize all devices
    console.print("  Device initialization... ");
    drivers.init_all_devices();
    console.println("OK");

    // Enable interrupts
    console.print("  Enabling interrupts... ");
    asm volatile ("sti");
    console.println("OK");

    // If we have boot info, we could parse it here for things like framebuffer info
    _ = boot_info; // Not used yet
}

// Main kernel loop
fn kernel_loop() void {
    console.println("Entering main kernel loop...");
    console.println("");
    console.println("=== ZigKern Interactive Shell ===");
    console.println("Available commands:");
    console.println("  help    - Show this help");
    console.println("  stats   - Show system statistics");
    console.println("  mem     - Show memory information");
    console.println("  ls      - List files");
    console.println("  time    - Show system time");
    console.println("  halt    - Halt the system");
    console.println("");
    console.print("ZigKern> ");

    var command_buffer: [64]u8 = undefined;
    var cmd_pos: usize = 0;

    // Interactive loop
    while (true) {
        // Check for keyboard input
        if (keyboard.read_char()) |ch| {
            if (ch == '\n') {
                console.println("");

                // Process command
                const command = command_buffer[0..cmd_pos];
                process_command(command);

                // Reset command buffer
                cmd_pos = 0;
                console.print("ZigKern> ");
            } else if (ch == 8 and cmd_pos > 0) {
                // Backspace
                cmd_pos -= 1;
                console.putchar(8); console.putchar(' '); console.putchar(8);
            } else if (ch >= ' ' and ch <= '~' and cmd_pos < command_buffer.len - 1) {
                // Regular character
                command_buffer[cmd_pos] = ch;
                cmd_pos += 1;
                console.putchar(ch);
            }
        }

        // Run scheduler periodically
        sched.yield();

        // Small delay to prevent busy waiting
        asm volatile ("hlt");
    }
}

fn process_command(command: []const u8) void {
    if (str_equal(command, "help")) {
        console.println("ZigKern commands:");
        console.println("  help    - Show this help");
        console.println("  stats   - Show system statistics");
        console.println("  mem     - Show memory information");
        console.println("  ls      - List files");
        console.println("  time    - Show system time");
        console.println("  halt    - Halt the system");
    } else if (str_equal(command, "stats")) {
        show_system_stats();
    } else if (str_equal(command, "mem")) {
        show_memory_info();
    } else if (str_equal(command, "ls")) {
        list_files();
    } else if (str_equal(command, "time")) {
        const stats = sched.get_scheduler_stats();
        console.print("System time: ");
        console.print_number(stats.scheduler_ticks);
        console.println(" ticks");
    } else if (str_equal(command, "halt")) {
        console.println("Halting system...");
        while (true) {
            asm volatile ("hlt");
        }
    } else if (command.len == 0) {
        // Empty command, do nothing
    } else {
        console.print("Unknown command: ");
        console.print(command);
        console.println(" (type 'help' for available commands)");
    }
}

fn show_system_stats() void {
    const sched_stats = sched.get_scheduler_stats();
    const vfs_stats = vfs.get_vfs_stats();
    const kb_stats = keyboard.get_keyboard_stats();

    console.println("=== System Statistics ===");
    console.print("Threads: ");
    console.print_number(sched_stats.total_threads);
    console.print(", Current: ");
    if (sched_stats.current_thread) |current| {
        console.print_number(current);
    } else {
        console.print("None");
    }
    console.print(", Ticks: ");
    console.print_number(sched_stats.scheduler_ticks);
    console.println("");

    console.print("Files: ");
    console.print_number(vfs_stats.total_files);
    console.print(", Directories: ");
    console.print_number(vfs_stats.total_directories);
    console.print(", Open FDs: ");
    console.print_number(vfs_stats.open_file_descriptors);
    console.println("");

    console.print("Keyboard buffer: ");
    console.print_number(kb_stats.buffer_count);
    console.print(" chars, Shift: ");
    console.print(if (kb_stats.shift_pressed) "Yes" else "No");
    console.print(", Ctrl: ");
    console.print(if (kb_stats.ctrl_pressed) "Yes" else "No");
    console.println("");
}

fn show_memory_info() void {
    const basic_stats = mm.get_stats();
    const adv_stats = advanced_mm.get_allocator_stats();

    console.println("=== Memory Information ===");
    console.print("Basic heap: ");
    console.print_number(basic_stats.used_heap);
    console.print("/");
    console.print_number(basic_stats.total_heap / 1024);
    console.print("KB, ");
    console.print_number(basic_stats.allocations);
    console.println(" allocations");

    console.print("Advanced heap: ");
    console.print_number(adv_stats.used_bytes / 1024);
    console.print("/");
    console.print_number(adv_stats.total_heap / 1024);
    console.print("KB, ");
    console.print_number(adv_stats.free_blocks);
    console.print(" free blocks");
    console.println("");

    console.print("Total allocations: ");
    console.print_number(adv_stats.total_allocations);
    console.print(", Total frees: ");
    console.print_number(adv_stats.total_frees);
    console.println("");
}

fn list_files() void {
    console.println("=== File Listing (//) ===");
    if (vfs.list_directory("/")) |entries| {
        for (entries) |entry| {
            const type_str = switch (entry.file_type) {
                .directory => "DIR ",
                .regular => "FILE",
                .symlink => "LINK",
                .device => "DEV ",
            };
            console.print(type_str);
            console.print("  ");
            console.print(entry.name);
            console.print(" (");
            console.print_number(entry.size);
            console.println(" bytes)");
        }
    } else {
        console.println("Error: Could not list directory");
    }
}

fn str_equal(a: []const u8, b: []const u8) bool {
    if (a.len != b.len) return false;
    for (0..a.len) |i| {
        if (a[i] != b[i]) return false;
    }
    return true;
}
