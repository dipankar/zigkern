const std = @import("std");
const memory = @import("../kernel/memory.zig");
const vfs = @import("../kernel/vfs.zig");
const fd_table = @import("../kernel/fd_table.zig");

pub const SyscallError = error{
    InvalidSyscall,
    InvalidArguments,
    PermissionDenied,
    ResourceUnavailable,
    NotImplemented,
};

pub const SyscallResult = union(enum) {
    success: i64,
    error_code: i32,
};

pub const SyscallFn = *const fn(arg1: u64, arg2: u64, arg3: u64, arg4: u64, arg5: u64, arg6: u64) SyscallResult;

// Linux errno constants
pub const LinuxErrno = enum(i32) {
    EPERM = 1,      // Operation not permitted
    ENOENT = 2,     // No such file or directory
    ESRCH = 3,      // No such process
    EINTR = 4,      // Interrupted system call
    EIO = 5,        // I/O error
    ENXIO = 6,      // No such device or address
    E2BIG = 7,      // Argument list too long
    ENOEXEC = 8,    // Exec format error
    EBADF = 9,      // Bad file number
    ECHILD = 10,    // No child processes
    EAGAIN = 11,    // Try again
    ENOMEM = 12,    // Out of memory
    EACCES = 13,    // Permission denied
    EFAULT = 14,    // Bad address
    ENOTBLK = 15,   // Block device required
    EBUSY = 16,     // Device or resource busy
    EEXIST = 17,    // File exists
    EXDEV = 18,     // Cross-device link
    ENODEV = 19,    // No such device
    ENOTDIR = 20,   // Not a directory
    EISDIR = 21,    // Is a directory
    EINVAL = 22,    // Invalid argument
    ENFILE = 23,    // File table overflow
    EMFILE = 24,    // Too many open files
    ENOTTY = 25,    // Not a typewriter
    ETXTBSY = 26,   // Text file busy
    EFBIG = 27,     // File too large
    ENOSPC = 28,    // No space left on device
    ESPIPE = 29,    // Illegal seek
    EROFS = 30,     // Read-only file system
    EMLINK = 31,    // Too many links
    EPIPE = 32,     // Broken pipe
    EDOM = 33,      // Math argument out of domain of func
    ERANGE = 34,    // Math result not representable
    ENAMETOOLONG = 36, // File name too long
    ENOSYS = 38,    // Function not implemented
};

// Syscall implementations are defined below

// Main syscall dispatch table - only implement what we need
const SYSCALL_TABLE = [_]?SyscallFn{
    syscall_read,           // 0
    syscall_write,          // 1
    null,                   // 2 - not implemented
    syscall_close,          // 3
    syscall_stat,           // 4
    syscall_fstat,          // 5
    null,                   // 6 - not implemented
    null,                   // 7 - not implemented
    syscall_lseek,          // 8
    syscall_mmap,           // 9
    null,                   // 10 - not implemented
    syscall_munmap,         // 11
    syscall_brk,            // 12
    null,                   // 13 - not implemented
    null,                   // 14 - not implemented
    null,                   // 15 - not implemented
    null,                   // 16 - not implemented
    null,                   // 17 - not implemented
    null,                   // 18 - not implemented
    null,                   // 19 - not implemented
    null,                   // 20 - not implemented
    null,                   // 21 - access (todo)
    null,                   // 22 - not implemented
    null,                   // 23 - not implemented
    null,                   // 24 - not implemented
    null,                   // 25 - not implemented
    null,                   // 26 - not implemented
    null,                   // 27 - not implemented
    null,                   // 28 - not implemented
    null,                   // 29 - not implemented
    null,                   // 30 - not implemented
    null,                   // 31 - not implemented
    null,                   // 32 - not implemented
    null,                   // 33 - not implemented
    null,                   // 34 - not implemented
    null,                   // 35 - not implemented
    null,                   // 36 - not implemented
    null,                   // 37 - not implemented
    null,                   // 38 - not implemented
    syscall_getpid,         // 39
    null,                   // 40 - not implemented
    null,                   // 41 - socket (todo)
    null,                   // 42 - connect (todo)
    null,                   // 43 - accept (todo)
    null,                   // 44 - not implemented
    null,                   // 45 - not implemented
    null,                   // 46 - not implemented
    null,                   // 47 - not implemented
    null,                   // 48 - not implemented
    null,                   // 49 - bind (todo)
    null,                   // 50 - listen (todo)
    null,                   // 51 - not implemented
    null,                   // 52 - not implemented
    null,                   // 53 - not implemented
    null,                   // 54 - not implemented
    null,                   // 55 - not implemented
    null,                   // 56 - clone (todo)
    null,                   // 57 - not implemented
    null,                   // 58 - not implemented
    null,                   // 59 - not implemented
    syscall_exit,           // 60
    // ... extend as needed up to 350+ syscalls
};

// Fast path dispatcher for common syscalls
pub fn fast_syscall_dispatch(syscall_num: u64, args: [6]u64) SyscallResult {
    switch (syscall_num) {
        0 => return syscall_read(args[0], args[1], args[2], 0, 0, 0),      // read
        1 => return syscall_write(args[0], args[1], args[2], 0, 0, 0),     // write
        3 => return syscall_close(args[0], 0, 0, 0, 0, 0),                 // close
        39 => return syscall_getpid(0, 0, 0, 0, 0, 0),                     // getpid
        60 => return syscall_exit(args[0], 0, 0, 0, 0, 0),                 // exit
        else => return dispatch_syscall(syscall_num, args),                // slow path
    }
}

// Main syscall dispatcher
pub fn dispatch_syscall(syscall_num: u64, args: [6]u64) SyscallResult {
    const syscall_index = @as(usize, @intCast(syscall_num));
    if (syscall_index >= SYSCALL_TABLE.len) {
        return SyscallResult{ .error_code = -@intFromEnum(LinuxErrno.ENOSYS) };
    }

    const syscall_fn = SYSCALL_TABLE[syscall_index];
    if (syscall_fn == null) {
        return SyscallResult{ .error_code = -@intFromEnum(LinuxErrno.ENOSYS) };
    }

    return syscall_fn.?(args[0], args[1], args[2], args[3], args[4], args[5]);
}

// Helper function to map internal errors to errno
pub fn map_internal_error_to_errno(err: anyerror) i32 {
    return switch (err) {
        error.OutOfMemory => -@intFromEnum(LinuxErrno.ENOMEM),
        error.FileNotFound => -@intFromEnum(LinuxErrno.ENOENT),
        error.PermissionDenied => -@intFromEnum(LinuxErrno.EACCES),
        error.InvalidArgument => -@intFromEnum(LinuxErrno.EINVAL),
        error.WouldBlock => -@intFromEnum(LinuxErrno.EAGAIN),
        error.BadFileDescriptor => -@intFromEnum(LinuxErrno.EBADF),
        error.NoSpaceLeft => -@intFromEnum(LinuxErrno.ENOSPC),
        error.BrokenPipe => -@intFromEnum(LinuxErrno.EPIPE),
        error.TooManyOpenFiles => -@intFromEnum(LinuxErrno.EMFILE),
        error.IsDirectory => -@intFromEnum(LinuxErrno.EISDIR),
        error.NotDirectory => -@intFromEnum(LinuxErrno.ENOTDIR),
        error.FileExists => -@intFromEnum(LinuxErrno.EEXIST),
        error.OperationNotSupported => -@intFromEnum(LinuxErrno.ENOSYS),
        error.InternalError => -@intFromEnum(LinuxErrno.EIO),
        error.BadAddress => -@intFromEnum(LinuxErrno.EFAULT),
        error.StringTooLong => -@intFromEnum(LinuxErrno.ENAMETOOLONG),
        else => -@intFromEnum(LinuxErrno.EIO), // Generic I/O error
    };
}

// Syscall implementations

fn syscall_read(fd: u64, buf_ptr: u64, count: u64, _: u64, _: u64, _: u64) SyscallResult {
    const fd_int = @as(i32, @intCast(fd));
    const ptr_addr = @as(usize, @intCast(buf_ptr));
    const len = @as(usize, @intCast(count));

    // Validate buffer pointer
    if (!memory.is_valid_user_pointer(ptr_addr, len)) {
        return SyscallResult{ .error_code = -@intFromEnum(LinuxErrno.EFAULT) };
    }

    const buffer = @as([*]u8, @ptrFromInt(ptr_addr))[0..len];

    const bytes_read = fd_table.read(fd_int, buffer) catch |err| {
        return SyscallResult{ .error_code = map_internal_error_to_errno(err) };
    };

    return SyscallResult{ .success = @intCast(bytes_read) };
}

fn syscall_write(fd: u64, buf_ptr: u64, count: u64, _: u64, _: u64, _: u64) SyscallResult {
    const fd_int = @as(i32, @intCast(fd));
    const ptr_addr = @as(usize, @intCast(buf_ptr));
    const len = @as(usize, @intCast(count));

    if (count == 0) {
        return SyscallResult{ .success = 0 };
    }

    // Validate buffer pointer
    if (!memory.is_valid_user_pointer(ptr_addr, len)) {
        return SyscallResult{ .error_code = -@intFromEnum(LinuxErrno.EFAULT) };
    }

    const buffer = @as([*]const u8, @ptrFromInt(ptr_addr))[0..len];

    const bytes_written = fd_table.write(fd_int, buffer) catch |err| {
        return SyscallResult{ .error_code = map_internal_error_to_errno(err) };
    };

    return SyscallResult{ .success = @intCast(bytes_written) };
}

fn syscall_close(fd: u64, _: u64, _: u64, _: u64, _: u64, _: u64) SyscallResult {
    const fd_int = @as(i32, @intCast(fd));

    fd_table.close(fd_int) catch |err| {
        return SyscallResult{ .error_code = map_internal_error_to_errno(err) };
    };

    return SyscallResult{ .success = 0 };
}

fn syscall_exit(status: u64, _: u64, _: u64, _: u64, _: u64, _: u64) SyscallResult {
    // In unikernel, exit means halt the system
    halt_system(@intCast(status));
    // This never returns
}

fn syscall_exit_group(status: u64, _: u64, _: u64, _: u64, _: u64, _: u64) SyscallResult {
    // Same as exit in unikernel context
    return syscall_exit(status, 0, 0, 0, 0, 0);
}

fn syscall_getpid(_: u64, _: u64, _: u64, _: u64, _: u64, _: u64) SyscallResult {
    // In unikernel, always return 1 (single process)
    return SyscallResult{ .success = 1 };
}

fn syscall_stat(pathname_ptr: u64, statbuf_ptr: u64, _: u64, _: u64, _: u64, _: u64) SyscallResult {
    const path_addr = @as(usize, @intCast(pathname_ptr));
    const stat_addr = @as(usize, @intCast(statbuf_ptr));

    // Get null-terminated string
    const path = get_user_string(path_addr) catch {
        return SyscallResult{ .error_code = -@intFromEnum(LinuxErrno.EFAULT) };
    };

    // Validate stat buffer pointer
    if (!memory.is_valid_user_pointer(stat_addr, @sizeOf(vfs.FileStat))) {
        return SyscallResult{ .error_code = -@intFromEnum(LinuxErrno.EFAULT) };
    }

    const file_stat = vfs.stat_path(path) orelse {
        return SyscallResult{ .error_code = -@intFromEnum(LinuxErrno.ENOENT) };
    };

    // Copy stat structure to user buffer
    const stat_buf = @as(*vfs.FileStat, @ptrFromInt(stat_addr));
    stat_buf.* = file_stat;

    return SyscallResult{ .success = 0 };
}

fn syscall_fstat(fd: u64, statbuf_ptr: u64, _: u64, _: u64, _: u64, _: u64) SyscallResult {
    const fd_int = @as(i32, @intCast(fd));
    const stat_addr = @as(usize, @intCast(statbuf_ptr));

    // Validate stat buffer pointer
    if (!memory.is_valid_user_pointer(stat_addr, @sizeOf(vfs.FileStat))) {
        return SyscallResult{ .error_code = -@intFromEnum(LinuxErrno.EFAULT) };
    }

    const file_stat = fd_table.fstat(fd_int) catch |err| {
        return SyscallResult{ .error_code = map_internal_error_to_errno(err) };
    };

    // Copy stat structure to user buffer
    const stat_buf = @as(*vfs.FileStat, @ptrFromInt(stat_addr));
    stat_buf.* = file_stat;

    return SyscallResult{ .success = 0 };
}

fn syscall_lseek(fd: u64, offset: u64, whence: u64, _: u64, _: u64, _: u64) SyscallResult {
    const fd_int = @as(i32, @intCast(fd));
    const offset_signed = @as(i64, @bitCast(offset));
    const whence_int = @as(i32, @intCast(whence));

    const new_offset = fd_table.lseek(fd_int, offset_signed, whence_int) catch |err| {
        return SyscallResult{ .error_code = map_internal_error_to_errno(err) };
    };

    return SyscallResult{ .success = new_offset };
}

fn syscall_mmap(addr: u64, length: u64, prot: u64, flags: u64, fd: u64, offset: u64) SyscallResult {
    _ = fd;
    _ = offset;
    const requested_addr = if (addr == 0) null else @as(?*anyopaque, @ptrFromInt(@as(usize, @intCast(addr))));
    const len = @as(usize, @intCast(length));

    // Validate parameters
    if (len == 0) {
        return SyscallResult{ .error_code = -@intFromEnum(LinuxErrno.EINVAL) };
    }

    // For now, only support anonymous mappings
    const MAP_ANONYMOUS: u64 = 0x20;
    if ((flags & MAP_ANONYMOUS) == 0) {
        return SyscallResult{ .error_code = -@intFromEnum(LinuxErrno.ENOSYS) };
    }

    _ = prot; // Ignore protection for now
    _ = requested_addr; // Ignore requested address for now

    const mapped_addr = memory.alloc(len) orelse {
        return SyscallResult{ .error_code = -@intFromEnum(LinuxErrno.ENOMEM) };
    };

    // Zero the memory
    const mem_slice = @as([*]u8, @ptrCast(mapped_addr))[0..len];
    @memset(mem_slice, 0);

    return SyscallResult{ .success = @intCast(@intFromPtr(mapped_addr)) };
}

fn syscall_munmap(addr: u64, length: u64, _: u64, _: u64, _: u64, _: u64) SyscallResult {
    _ = length;
    const ptr = @as(*anyopaque, @ptrFromInt(@as(usize, @intCast(addr))));

    // For our simple allocator, just free the pointer
    memory.free(ptr);
    return SyscallResult{ .success = 0 };
}

fn syscall_brk(addr: u64, _: u64, _: u64, _: u64, _: u64, _: u64) SyscallResult {
    // Simple brk implementation - just return current "break"
    // In a real implementation, this would manage heap growth
    _ = addr;

    // Return a fixed value for now
    const current_brk = 0x10000000; // 256MB mark
    return SyscallResult{ .success = current_brk };
}

// Helper function to get null-terminated string from user space
fn get_user_string(addr: usize) ![]const u8 {
    if (!memory.is_valid_user_pointer(addr, 1)) {
        return error.BadAddress;
    }

    // Find string length (scan for null terminator)
    var len: usize = 0;
    const max_len = 4096; // Reasonable limit
    const ptr = @as([*]const u8, @ptrFromInt(addr));

    while (len < max_len) {
        if (!memory.is_valid_user_pointer(addr + len, 1)) {
            return error.BadAddress;
        }
        if (ptr[len] == 0) break;
        len += 1;
    }

    if (len == max_len) {
        return error.StringTooLong;
    }

    return ptr[0..len];
}

// External functions that need to be implemented elsewhere
extern fn console_write_raw(ptr: [*]const u8, len: usize) void;
extern fn halt_system(status: i32) noreturn;