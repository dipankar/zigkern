// vfs.zig - Virtual File System for unikernel

const std = @import("std");
const console = @import("console.zig");
const memory = @import("memory.zig");

// File types
pub const FileType = enum(u8) {
    regular = 1,
    directory = 2,
    character_device = 3,
    block_device = 4,
    symlink = 5,
    socket = 6,
    fifo = 7,
};

// File permissions (Unix-style)
pub const FileMode = packed struct {
    other_execute: bool = false,
    other_write: bool = false,
    other_read: bool = false,
    group_execute: bool = false,
    group_write: bool = false,
    group_read: bool = false,
    owner_execute: bool = false,
    owner_write: bool = false,
    owner_read: bool = false,
    sticky: bool = false,
    setgid: bool = false,
    setuid: bool = false,
    file_type: u4 = 0,

    pub fn to_unix_mode(self: FileMode) u32 {
        var mode: u32 = 0;
        if (self.other_execute) mode |= 0o001;
        if (self.other_write) mode |= 0o002;
        if (self.other_read) mode |= 0o004;
        if (self.group_execute) mode |= 0o010;
        if (self.group_write) mode |= 0o020;
        if (self.group_read) mode |= 0o040;
        if (self.owner_execute) mode |= 0o100;
        if (self.owner_write) mode |= 0o200;
        if (self.owner_read) mode |= 0o400;
        if (self.sticky) mode |= 0o1000;
        if (self.setgid) mode |= 0o2000;
        if (self.setuid) mode |= 0o4000;
        mode |= (@as(u32, self.file_type) << 12);
        return mode;
    }
};

// File status information (for stat syscall)
pub const FileStat = struct {
    dev: u64 = 1,           // Device ID
    ino: u64,               // Inode number
    mode: u32,              // File mode (type + permissions)
    nlink: u64 = 1,         // Number of hard links
    uid: u32 = 0,           // User ID
    gid: u32 = 0,           // Group ID
    rdev: u64 = 0,          // Device ID (if special file)
    size: u64,              // File size in bytes
    blksize: u64 = 4096,    // Block size for filesystem I/O
    blocks: u64,            // Number of 512B blocks allocated
    atime: u64 = 0,         // Access time
    mtime: u64 = 0,         // Modification time
    ctime: u64 = 0,         // Status change time
};

// Simple directory with fixed number of children
const MAX_CHILDREN = 32;

// VFS node (inode equivalent)
pub const VfsNode = struct {
    inode: u64,
    name: []const u8,
    file_type: FileType,
    mode: FileMode,
    size: u64,
    data: ?[]u8, // For in-memory files
    parent: ?*VfsNode,
    children: ?[MAX_CHILDREN]?*VfsNode, // Simple fixed array for directories
    child_count: usize,

    pub fn init(_: std.mem.Allocator, inode: u64, name: []const u8, file_type: FileType) !*VfsNode {
        const node = @as(*VfsNode, @ptrCast(@alignCast(memory.alloc(@sizeOf(VfsNode)) orelse return error.OutOfMemory)));

        // Copy name
        const name_copy = @as([*]u8, @ptrCast(@alignCast(memory.alloc(name.len) orelse return error.OutOfMemory)))[0..name.len];
        @memcpy(name_copy, name);

        node.* = VfsNode{
            .inode = inode,
            .name = name_copy,
            .file_type = file_type,
            .mode = default_mode_for_type(file_type),
            .size = 0,
            .data = null,
            .parent = null,
            .children = if (file_type == .directory) [_]?*VfsNode{null} ** MAX_CHILDREN else null,
            .child_count = 0,
        };

        return node;
    }

    pub fn deinit(self: *VfsNode) void {
        if (self.children) |children| {
            for (children) |maybe_child| {
                if (maybe_child) |child| {
                    child.deinit();
                }
            }
        }
        if (self.data) |data| {
            memory.free(data.ptr);
        }
        memory.free(@ptrCast(self.name.ptr));
        memory.free(self);
    }

    pub fn add_child(self: *VfsNode, child: *VfsNode) !void {
        if (self.file_type != .directory) return error.NotDirectory;
        if (self.children) |*children| {
            if (self.child_count >= MAX_CHILDREN) return error.TooManyChildren;
            children[self.child_count] = child;
            self.child_count += 1;
            child.parent = self;
        }
    }

    pub fn find_child(self: *VfsNode, name: []const u8) ?*VfsNode {
        if (self.children) |children| {
            for (children[0..self.child_count]) |maybe_child| {
                if (maybe_child) |child| {
                    if (std.mem.eql(u8, child.name, name)) {
                        return child;
                    }
                }
            }
        }
        return null;
    }

    pub fn to_stat(self: *VfsNode) FileStat {
        const mode = self.mode.to_unix_mode() | (@as(u32, @intFromEnum(self.file_type)) << 12);
        const blocks = (self.size + 511) / 512; // Round up to 512-byte blocks

        return FileStat{
            .ino = self.inode,
            .mode = mode,
            .size = self.size,
            .blocks = blocks,
        };
    }
};

fn default_mode_for_type(file_type: FileType) FileMode {
    return switch (file_type) {
        .directory => FileMode{
            .owner_read = true,
            .owner_write = true,
            .owner_execute = true,
            .group_read = true,
            .group_execute = true,
            .other_read = true,
            .other_execute = true,
        },
        .regular => FileMode{
            .owner_read = true,
            .owner_write = true,
            .group_read = true,
            .other_read = true,
        },
        else => FileMode{
            .owner_read = true,
            .owner_write = true,
        },
    };
}

// Simple in-memory filesystem
pub const MemoryFilesystem = struct {
    allocator: std.mem.Allocator,
    root: *VfsNode,
    next_inode: u64,

    pub fn init(allocator: std.mem.Allocator) !MemoryFilesystem {
        const root = try VfsNode.init(allocator, 1, "/", .directory);
        return MemoryFilesystem{
            .allocator = allocator,
            .root = root,
            .next_inode = 2,
        };
    }

    pub fn deinit(self: *MemoryFilesystem) void {
        self.root.deinit();
    }

    fn allocate_inode(self: *MemoryFilesystem) u64 {
        const inode = self.next_inode;
        self.next_inode += 1;
        return inode;
    }

    pub fn resolve_path(self: *MemoryFilesystem, path: []const u8) ?*VfsNode {
        if (path.len == 0 or path[0] != '/') return null;
        if (std.mem.eql(u8, path, "/")) return self.root;

        var current = self.root;
        var remaining = path[1..]; // Skip leading '/'

        while (remaining.len > 0) {
            // Find next path component
            const slash_pos = std.mem.indexOfScalar(u8, remaining, '/');
            const component = if (slash_pos) |pos| remaining[0..pos] else remaining;

            // Look for child with this name
            current = current.find_child(component) orelse return null;

            // Move to next component
            if (slash_pos) |pos| {
                remaining = remaining[pos + 1..];
            } else {
                break;
            }
        }

        return current;
    }

    pub fn create_file(self: *MemoryFilesystem, path: []const u8, file_type: FileType) !*VfsNode {
        // Split path into directory and filename
        const last_slash = std.mem.lastIndexOfScalar(u8, path, '/') orelse return error.InvalidPath;
        const dir_path = path[0..last_slash];
        const filename = path[last_slash + 1..];

        if (filename.len == 0) return error.InvalidPath;

        // Find parent directory
        const parent = if (dir_path.len == 0) self.root else self.resolve_path(dir_path) orelse return error.NotFound;
        if (parent.file_type != .directory) return error.NotDirectory;

        // Check if file already exists
        if (parent.find_child(filename) != null) return error.FileExists;

        // Create new node
        const inode = self.allocate_inode();
        const node = try VfsNode.init(undefined, inode, filename, file_type);
        try parent.add_child(node);

        return node;
    }

    pub fn create_directory(self: *MemoryFilesystem, path: []const u8) !*VfsNode {
        return self.create_file(path, .directory);
    }

    pub fn write_file(_: *MemoryFilesystem, node: *VfsNode, data: []const u8) !void {
        if (node.file_type != .regular) return error.IsDirectory;

        // Free existing data
        if (node.data) |old_data| {
            memory.free(old_data.ptr);
        }

        // Allocate new data
        if (data.len > 0) {
            const new_data = @as([*]u8, @ptrCast(@alignCast(memory.alloc(data.len) orelse return error.OutOfMemory)))[0..data.len];
            @memcpy(new_data, data);
            node.data = new_data;
        } else {
            node.data = null;
        }

        node.size = data.len;
    }

    pub fn read_file(self: *MemoryFilesystem, node: *VfsNode, buffer: []u8, offset: u64) usize {
        _ = self;
        if (node.file_type != .regular) return 0;
        if (node.data == null) return 0;

        const data = node.data.?;
        const offset_usize = @as(usize, @intCast(offset));
        if (offset_usize >= data.len) return 0;

        const available = data.len - offset_usize;
        const to_read = @min(buffer.len, available);

        @memcpy(buffer[0..to_read], data[offset_usize..offset_usize + to_read]);
        return to_read;
    }
};

// Global filesystem instance
var filesystem: ?MemoryFilesystem = null;

pub fn init() !void {
    // Create root node directly
    const root = try VfsNode.init(undefined, 1, "/", .directory);

    filesystem = MemoryFilesystem{
        .allocator = undefined, // Not used
        .root = root,
        .next_inode = 2,
    };

    console.println("VFS initialized");

    // Create some basic directories and files
    _ = try filesystem.?.create_directory("/tmp");
    _ = try filesystem.?.create_directory("/dev");
    _ = try filesystem.?.create_directory("/proc");

    // Create /dev/null
    const dev_null = try filesystem.?.create_file("/dev/null", .character_device);
    dev_null.mode = FileMode{
        .owner_read = true,
        .owner_write = true,
        .group_read = true,
        .group_write = true,
        .other_read = true,
        .other_write = true,
    };

    // Create /proc/version
    const proc_version = try filesystem.?.create_file("/proc/version", .regular);
    try filesystem.?.write_file(proc_version, "ZigKern Unikernel v0.1.0");

    console.println("Basic filesystem structure created");
}

pub fn get_filesystem() ?*MemoryFilesystem {
    return if (filesystem) |*fs| fs else null;
}

// Helper functions for syscalls
pub fn stat_path(path: []const u8) ?FileStat {
    const fs = get_filesystem() orelse return null;
    const node = fs.resolve_path(path) orelse return null;
    return node.to_stat();
}

pub fn open_file(path: []const u8, flags: u32, mode: u32) ?*VfsNode {
    _ = flags;
    _ = mode;
    const fs = get_filesystem() orelse return null;
    return fs.resolve_path(path);
}