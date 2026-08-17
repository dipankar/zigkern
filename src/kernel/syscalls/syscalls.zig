// syscalls.zig - System call interface

const mm = @import("../mm/mm.zig");
const sched = @import("../sched/sched.zig");
const drivers = @import("../drivers/drivers.zig");

// System call numbers
pub const SyscallNumber = enum(u32) {
    write = 1,
    read = 2,
    exit = 3,
    allocate = 4,
    free = 5,
    create_thread = 6,
    yield = 7,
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
        else => null,
    };
}
