// fd_table.zig - File descriptor table management

const std = @import("std");
const console = @import("console.zig");
const vfs = @import("vfs.zig");

// File descriptor entry
pub const FileDescriptor = struct {
    vfs_node: ?*vfs.VfsNode,
    offset: u64,
    flags: u32,
    is_open: bool,
    ref_count: u32,

    pub fn init() FileDescriptor {
        return FileDescriptor{
            .vfs_node = null,
            .offset = 0,
            .flags = 0,
            .is_open = false,
            .ref_count = 0,
        };
    }

    pub fn open(vfs_node: *vfs.VfsNode, flags: u32) FileDescriptor {
        return FileDescriptor{
            .vfs_node = vfs_node,
            .offset = 0,
            .flags = flags,
            .is_open = true,
            .ref_count = 1,
        };
    }

    pub fn close(self: *FileDescriptor) void {
        if (self.ref_count > 0) {
            self.ref_count -= 1;
            if (self.ref_count == 0) {
                self.is_open = false;
                self.vfs_node = null;
            }
        }
    }

    pub fn duplicate(self: *FileDescriptor) FileDescriptor {
        var new_fd = self.*;
        new_fd.ref_count = 1;
        if (self.is_open) {
            self.ref_count += 1;
        }
        return new_fd;
    }
};

// File descriptor table
const MAX_FILE_DESCRIPTORS = 1024;
var fd_table: [MAX_FILE_DESCRIPTORS]FileDescriptor = undefined;
var fd_table_initialized: bool = false;

// Open flags (Linux-compatible)
pub const OpenFlags = struct {
    pub const O_RDONLY: u32 = 0;
    pub const O_WRONLY: u32 = 1;
    pub const O_RDWR: u32 = 2;
    pub const O_CREAT: u32 = 0o100;
    pub const O_EXCL: u32 = 0o200;
    pub const O_NOCTTY: u32 = 0o400;
    pub const O_TRUNC: u32 = 0o1000;
    pub const O_APPEND: u32 = 0o2000;
    pub const O_NONBLOCK: u32 = 0o4000;
    pub const O_DSYNC: u32 = 0o10000;
    pub const O_SYNC: u32 = 0o4010000;
    pub const O_RSYNC: u32 = 0o4010000;
    pub const O_DIRECTORY: u32 = 0o200000;
    pub const O_NOFOLLOW: u32 = 0o400000;
    pub const O_CLOEXEC: u32 = 0o2000000;
};

pub fn init() void {
    if (fd_table_initialized) return;

    // Initialize all file descriptors as closed
    for (0..MAX_FILE_DESCRIPTORS) |i| {
        fd_table[i] = FileDescriptor.init();
    }

    // Set up standard file descriptors (stdin, stdout, stderr)
    // For now, these are special cases handled in syscalls
    fd_table[0] = FileDescriptor{
        .vfs_node = null, // stdin - no VFS node yet
        .offset = 0,
        .flags = OpenFlags.O_RDONLY,
        .is_open = true,
        .ref_count = 1,
    };

    fd_table[1] = FileDescriptor{
        .vfs_node = null, // stdout - handled by console
        .offset = 0,
        .flags = OpenFlags.O_WRONLY,
        .is_open = true,
        .ref_count = 1,
    };

    fd_table[2] = FileDescriptor{
        .vfs_node = null, // stderr - handled by console
        .offset = 0,
        .flags = OpenFlags.O_WRONLY,
        .is_open = true,
        .ref_count = 1,
    };

    fd_table_initialized = true;
    console.println("File descriptor table initialized");
}

// Allocate a new file descriptor
pub fn allocate_fd() ?u32 {
    if (!fd_table_initialized) init();

    // Start from 3 (after stdin, stdout, stderr)
    for (3..MAX_FILE_DESCRIPTORS) |i| {
        if (!fd_table[i].is_open) {
            return @intCast(i);
        }
    }
    return null; // No free file descriptors
}

// Open a file and return file descriptor
pub fn open(path: []const u8, flags: u32, mode: u32) !i32 {
    if (!fd_table_initialized) init();

    const vfs_node = vfs.open_file(path, flags, mode) orelse return error.FileNotFound;
    const fd_num = allocate_fd() orelse return error.TooManyOpenFiles;

    fd_table[fd_num] = FileDescriptor.open(vfs_node, flags);
    return @intCast(fd_num);
}

// Get file descriptor by number
pub fn get_fd(fd_num: i32) ?*FileDescriptor {
    if (!fd_table_initialized) init();
    if (fd_num < 0 or fd_num >= MAX_FILE_DESCRIPTORS) return null;

    const index = @as(usize, @intCast(fd_num));
    if (fd_table[index].is_open) {
        return &fd_table[index];
    }
    return null;
}

// Close a file descriptor
pub fn close(fd_num: i32) !void {
    if (!fd_table_initialized) init();
    if (fd_num < 0 or fd_num >= MAX_FILE_DESCRIPTORS) return error.BadFileDescriptor;

    const index = @as(usize, @intCast(fd_num));
    if (!fd_table[index].is_open) return error.BadFileDescriptor;

    // Can't close stdin, stdout, stderr
    if (fd_num <= 2) return error.BadFileDescriptor;

    fd_table[index].close();
}

// Duplicate a file descriptor
pub fn dup(old_fd: i32) !i32 {
    if (!fd_table_initialized) init();

    const old_descriptor = get_fd(old_fd) orelse return error.BadFileDescriptor;
    const new_fd_num = allocate_fd() orelse return error.TooManyOpenFiles;

    fd_table[new_fd_num] = old_descriptor.duplicate();
    return @intCast(new_fd_num);
}

// Duplicate a file descriptor to a specific fd number
pub fn dup2(old_fd: i32, new_fd: i32) !i32 {
    if (!fd_table_initialized) init();

    if (new_fd < 0 or new_fd >= MAX_FILE_DESCRIPTORS) return error.BadFileDescriptor;

    const old_descriptor = get_fd(old_fd) orelse return error.BadFileDescriptor;

    // If new_fd is already open, close it first
    if (fd_table[@intCast(new_fd)].is_open) {
        fd_table[@intCast(new_fd)].close();
    }

    fd_table[@intCast(new_fd)] = old_descriptor.duplicate();
    return new_fd;
}

// Read from file descriptor
pub fn read(fd_num: i32, buffer: []u8) !usize {
    if (!fd_table_initialized) init();

    const fd = get_fd(fd_num) orelse return error.BadFileDescriptor;

    // Special case for stdin
    if (fd_num == 0) {
        return error.OperationNotSupported; // No stdin implementation yet
    }

    // Check if file is readable
    if ((fd.flags & 0x3) == OpenFlags.O_WRONLY) {
        return error.BadFileDescriptor;
    }

    const vfs_node = fd.vfs_node orelse return error.BadFileDescriptor;
    const filesystem = vfs.get_filesystem() orelse return error.InternalError;

    const bytes_read = filesystem.read_file(vfs_node, buffer, fd.offset);
    fd.offset += bytes_read;
    return bytes_read;
}

// Write to file descriptor
pub fn write(fd_num: i32, data: []const u8) !usize {
    if (!fd_table_initialized) init();

    const fd = get_fd(fd_num) orelse return error.BadFileDescriptor;

    // Special case for stdout/stderr
    if (fd_num == 1 or fd_num == 2) {
        console.print(data);
        return data.len;
    }

    // Check if file is writable
    if ((fd.flags & 0x3) == OpenFlags.O_RDONLY) {
        return error.BadFileDescriptor;
    }

    const vfs_node = fd.vfs_node orelse return error.BadFileDescriptor;
    const filesystem = vfs.get_filesystem() orelse return error.InternalError;

    if (vfs_node.file_type != .regular) {
        return error.IsDirectory;
    }

    // For simplicity, we'll overwrite the entire file
    // A real implementation would support append mode and offset writing
    try filesystem.write_file(vfs_node, data);
    fd.offset = data.len;
    return data.len;
}

// Seek in file
pub fn lseek(fd_num: i32, offset: i64, whence: i32) !i64 {
    if (!fd_table_initialized) init();

    const fd = get_fd(fd_num) orelse return error.BadFileDescriptor;
    const vfs_node = fd.vfs_node orelse return error.BadFileDescriptor;

    const new_offset: u64 = switch (whence) {
        0 => blk: { // SEEK_SET
            if (offset < 0) return error.InvalidArgument;
            break :blk @intCast(offset);
        },
        1 => blk: { // SEEK_CUR
            const current = @as(i64, @intCast(fd.offset));
            const result = current + offset;
            if (result < 0) return error.InvalidArgument;
            break :blk @intCast(result);
        },
        2 => blk: { // SEEK_END
            const size = @as(i64, @intCast(vfs_node.size));
            const result = size + offset;
            if (result < 0) return error.InvalidArgument;
            break :blk @intCast(result);
        },
        else => return error.InvalidArgument,
    };

    fd.offset = new_offset;
    return @intCast(new_offset);
}

// Get file status
pub fn fstat(fd_num: i32) !vfs.FileStat {
    if (!fd_table_initialized) init();

    const fd = get_fd(fd_num) orelse return error.BadFileDescriptor;

    // Special cases for standard descriptors
    if (fd_num >= 0 and fd_num <= 2) {
        return vfs.FileStat{
            .ino = @intCast(fd_num + 1),
            .mode = if (fd_num == 0) 0o020000 | 0o644 else 0o020000 | 0o200, // character device
            .size = 0,
            .blocks = 0,
        };
    }

    const vfs_node = fd.vfs_node orelse return error.BadFileDescriptor;
    return vfs_node.to_stat();
}

// Print file descriptor table for debugging
pub fn print_fd_table() void {
    if (!fd_table_initialized) init();

    console.println("\n=== File Descriptor Table ===");
    var open_count: usize = 0;

    for (0..MAX_FILE_DESCRIPTORS) |i| {
        if (fd_table[i].is_open) {
            console.print("FD ");
            console.print_number(i);
            console.print(": flags=");
            console.print_hex(fd_table[i].flags);
            console.print(" offset=");
            console.print_number(fd_table[i].offset);
            console.print(" refs=");
            console.print_number(fd_table[i].ref_count);
            if (fd_table[i].vfs_node) |node| {
                console.print(" file=");
                console.print(node.name);
            } else if (i == 0) {
                console.print(" stdin");
            } else if (i == 1) {
                console.print(" stdout");
            } else if (i == 2) {
                console.print(" stderr");
            }
            console.println("");
            open_count += 1;
        }
    }

    console.print("Total open file descriptors: ");
    console.print_number(open_count);
    console.println("");
    console.println("============================\n");
}