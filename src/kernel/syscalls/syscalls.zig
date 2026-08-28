// syscalls.zig - System call interface

const mm = @import("../mm/mm.zig");
const sched = @import("../sched/sched.zig");
const drivers = @import("../drivers/drivers.zig");
const vfs = @import("../fs/vfs.zig");
const advanced_mm = @import("../mm/allocator.zig");

// System call numbers
pub const SyscallNumber = enum(u32) {
    write = 1,
    read = 2,
    exit = 3,
    allocate = 4,
    free = 5,
    create_thread = 6,
    yield = 7,
    open = 8,
    close = 9,
    seek = 10,
    getpid = 11,
    sleep = 12,
    get_time = 13,
    list_dir = 14,
    get_stats = 15,
};

// System call error codes
pub const SyscallError = error{
    InvalidSyscall,
    InvalidArgument,
    OutOfMemory,
    PermissionDenied,
    SchedulerNotInitialized,
    DriverManagerNotInitialized,
};

// System call context
pub const SyscallContext = struct {
    syscall_number: SyscallNumber,
    arg1: usize,
    arg2: usize,
    arg3: usize,
    arg4: usize,
};

// Handle a system call
pub fn handle_syscall(context: SyscallContext) SyscallError!usize {
    switch (context.syscall_number) {
        .write => {
            // Linux-style write: fd, buffer, count
            const fd = context.arg1;
            const buffer = @as([*]const u8, @ptrFromInt(context.arg2));
            const count: usize = context.arg3;

            // Handle stdout (fd = 1) and stderr (fd = 2) to console
            if (fd == 1 or fd == 2) {
                const slice = buffer[0..count];
                if (drivers.find_device("console")) |dev| {
                    return dev.write(slice);
                }
                return count; // Return count even if no device (for compatibility)
            }

            // For other file descriptors, use VFS if available
            const slice = buffer[0..count];
            const bytes_written = vfs.write(@as(u32, @truncate(fd)), slice);
            if (bytes_written > 0) {
                return bytes_written;
            }

            return 0; // Failed
        },
        .read => {
            // Read from input (not implemented yet)
            return SyscallError.InvalidArgument;
        },
        .exit => {
            // Exit the current process/thread
            // std.debug.print("Syscall: Exit called with code {}\n", .{context.arg1});
            // In a real implementation, this would terminate the calling process
            return context.arg1;
        },
        .allocate => {
            // Allocate memory
            const size = context.arg1;
            if (mm.allocate(size)) |memory| {
                return @intFromPtr(memory.ptr);
            } else {
                return SyscallError.OutOfMemory;
            }
        },
        .free => {
            // Free memory
            const ptr = @as([*]u8, @ptrFromInt(context.arg1));
            const size = context.arg2;
            const slice = ptr[0..size];
            mm.free(slice);
            return 0;
        },
        .create_thread => {
            // Creating threads via syscall not supported in this minimal build
            return SyscallError.InvalidArgument;
        },
        .yield => {
            // Yield the current thread
            sched.yield();
            return 0;
        },
        .open => {
            // Open file: arg1 = path pointer, arg2 = path length, arg3 = mode
            const path_ptr = @as([*]const u8, @ptrFromInt(context.arg1));
            const path_len = context.arg2;
            const mode_bits = context.arg3;

            const path = path_ptr[0..path_len];
            const mode = vfs.FileMode{
                .read = (mode_bits & 1) != 0,
                .write = (mode_bits & 2) != 0,
                .execute = (mode_bits & 4) != 0,
            };

            if (vfs.open(path, mode)) |fd| {
                return fd;
            } else {
                return 0xFFFFFFFF; // Invalid FD
            }
        },
        .close => {
            // Close file: arg1 = file descriptor
            const fd = @as(u32, @truncate(context.arg1));
            if (vfs.close(fd)) {
                return 0;
            } else {
                return 0xFFFFFFFF;
            }
        },
        .seek => {
            // Seek in file: arg1 = fd, arg2 = offset, arg3 = whence
            // Simple implementation - not fully implemented yet
            return context.arg2; // Return new position
        },
        .getpid => {
            // Get process ID (simplified)
            return 1; // Always return PID 1 for now
        },
        .sleep => {
            // Sleep for specified milliseconds
            const ms = context.arg1;
            // Simple busy wait (in real implementation, would use timer)
            var i: usize = 0;
            while (i < ms * 1000) : (i += 1) {
                asm volatile ("nop");
            }
            return 0;
        },
        .get_time => {
            // Get system time (simplified - just return tick count)
            const stats = sched.get_scheduler_stats();
            return stats.scheduler_ticks;
        },
        .list_dir => {
            // List directory: arg1 = path pointer, arg2 = path length
            const path_ptr = @as([*]const u8, @ptrFromInt(context.arg1));
            const path_len = context.arg2;
            const path = path_ptr[0..path_len];

            if (vfs.list_directory(path)) |entries| {
                return entries.len;
            } else {
                return 0;
            }
        },
        .get_stats => {
            // Get system statistics: arg1 = stats type
            const stats_type = context.arg1;
            switch (stats_type) {
                1 => { // Memory stats
                    const stats = advanced_mm.get_allocator_stats();
                    return stats.free_bytes;
                },
                2 => { // Scheduler stats
                    const stats = sched.get_scheduler_stats();
                    return stats.total_threads;
                },
                3 => { // VFS stats
                    const stats = vfs.get_vfs_stats();
                    return stats.total_files;
                },
                else => return 0,
            }
        },
    }
}

// Global system call handler
pub fn syscall(syscall_number: u32, arg1: usize, arg2: usize, arg3: usize, arg4: usize) usize {
    const sn = to_syscall(syscall_number) orelse return 0xFFFFFFFF; // Invalid syscall
    const context = SyscallContext{
        .syscall_number = sn,
        .arg1 = arg1,
        .arg2 = arg2,
        .arg3 = arg3,
        .arg4 = arg4,
    };
    return handle_syscall(context) catch |err| switch (err) {
        SyscallError.InvalidSyscall => 0xFFFFFFFF,
        SyscallError.InvalidArgument => 0xFFFFFFFE,
        SyscallError.OutOfMemory => 0xFFFFFFFD,
        SyscallError.PermissionDenied => 0xFFFFFFFC,
        SyscallError.SchedulerNotInitialized => 0xFFFFFFFB,
        SyscallError.DriverManagerNotInitialized => 0xFFFFFFFA,
    };
}

// Initialize the system call interface
pub fn init_syscalls() void {
    // std.debug.print("Syscalls: Initialized\n", .{});
}

// Map integer to SyscallNumber supporting both native and Linux syscalls
fn to_syscall(n: u32) ?SyscallNumber {
    return switch (n) {
        // Linux syscall compatibility (for Redis)
        1 => .exit,     // Linux sys_exit
        4 => .write,    // Linux sys_write

        // Native ZigKern syscalls (original numbering)
        2 => .read,
        3 => .exit,     // Keep original for backward compatibility
        5 => .allocate,  // Shifted from 4
        6 => .free,      // Shifted from 5
        7 => .create_thread, // Shifted from 6
        8 => .yield,     // Shifted from 7
        9 => .open,      // Shifted from 8
        10 => .close,    // Shifted from 9
        11 => .seek,     // Shifted from 10
        12 => .getpid,   // Shifted from 11
        13 => .sleep,    // Shifted from 12
        14 => .get_time, // Shifted from 13
        15 => .list_dir, // Shifted from 14
        16 => .get_stats, // Shifted from 15
        else => null,
    };
}
