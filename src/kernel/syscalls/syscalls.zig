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
            // Write to console device if available
            const buffer = @as([*]const u8, @ptrFromInt(context.arg1));
            const count: usize = context.arg2;
            const slice = buffer[0..count];
            if (drivers.find_device("console")) |dev| {
                return dev.write(slice);
            }
            return 0;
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

// Map integer to SyscallNumber without std
fn to_syscall(n: u32) ?SyscallNumber {
    return switch (n) {
        1 => .write,
        2 => .read,
        3 => .exit,
        4 => .allocate,
        5 => .free,
        6 => .create_thread,
        7 => .yield,
        8 => .open,
        9 => .close,
        10 => .seek,
        11 => .getpid,
        12 => .sleep,
        13 => .get_time,
        14 => .list_dir,
        15 => .get_stats,
        else => null,
    };
}
