// vfs.zig - Virtual File System

const console = @import("../console.zig");
const mm = @import("../mm/allocator.zig");

// File types
pub const FileType = enum {
    regular,
    directory,
    symlink,
    device,
};

// File permissions
pub const FileMode = struct {
    read: bool = false,
    write: bool = false,
    execute: bool = false,
};

// File descriptor
pub const FileDescriptor = struct {
    id: u32,
    file: *File,
    position: usize,
    mode: FileMode,
};

// File structure
pub const File = struct {
    name: []const u8,
    file_type: FileType,
    size: usize,
    data: ?[]u8,
    parent: ?*Directory,

    pub fn read(self: *File, buffer: []u8, offset: usize) usize {
        if (self.data == null or offset >= self.size) return 0;

        const data = self.data.?;
        const available = self.size - offset;
        const to_read = @min(buffer.len, available);

        for (0..to_read) |i| {
            buffer[i] = data[offset + i];
        }

        return to_read;
    }

    pub fn write(self: *File, data: []const u8, offset: usize) !usize {
        // For simplicity, files are fixed size for now
        if (self.data == null) return error.NoData;

        const file_data = self.data.?;
        const available = file_data.len - offset;
        const to_write = @min(data.len, available);

        for (0..to_write) |i| {
            file_data[offset + i] = data[i];
        }

        self.size = @max(self.size, offset + to_write);
        return to_write;
    }
};

// Directory structure
pub const Directory = struct {
    base: File,
    entries: [MAX_DIR_ENTRIES]*File,
    entry_count: usize,

    const MAX_DIR_ENTRIES = 64;

    pub fn add_entry(self: *Directory, file: *File) !void {
        if (self.entry_count >= MAX_DIR_ENTRIES) return error.DirectoryFull;

        self.entries[self.entry_count] = file;
        self.entry_count += 1;
        file.parent = self;
    }

    pub fn find_entry(self: *Directory, name: []const u8) ?*File {
        for (0..self.entry_count) |i| {
            const entry = self.entries[i];
            if (str_equal(entry.name, name)) {
                return entry;
            }
        }
        return null;
    }

    pub fn list_entries(self: *Directory) []const *File {
        return self.entries[0..self.entry_count];
    }
};

// File system state
var root_directory: ?*Directory = null;
var next_fd_id: u32 = 1;
var open_files: [MAX_OPEN_FILES]?FileDescriptor = [_]?FileDescriptor{null} ** MAX_OPEN_FILES;

const MAX_OPEN_FILES = 256;

pub fn init_vfs() void {
    console.print("    Initializing VFS... ");

    // Create root directory
    if (mm.allocate_advanced(@sizeOf(Directory))) |mem| {
        const root_dir = @as(*Directory, @ptrCast(@alignCast(mem.ptr)));
        root_dir.base = File{
            .name = "/",
            .file_type = .directory,
            .size = 0,
            .data = null,
            .parent = null,
        };
        root_dir.entry_count = 0;
        root_directory = root_dir;

        // Create some initial files
        create_initial_files() catch {
            console.println("FAILED - Could not create initial files");
            return;
        };

        console.println("OK");
    } else {
        console.println("FAILED - Out of memory");
    }
}

fn create_initial_files() !void {
    const root = root_directory.?;

    // Create /etc directory
    if (mm.allocate_advanced(@sizeOf(Directory))) |etc_mem| {
        const etc_dir = @as(*Directory, @ptrCast(@alignCast(etc_mem.ptr)));
        etc_dir.base = File{
            .name = "etc",
            .file_type = .directory,
            .size = 0,
            .data = null,
            .parent = root,
        };
        etc_dir.entry_count = 0;
        try root.add_entry(&etc_dir.base);
    }

    // Create /tmp directory
    if (mm.allocate_advanced(@sizeOf(Directory))) |tmp_mem| {
        const tmp_dir = @as(*Directory, @ptrCast(@alignCast(tmp_mem.ptr)));
        tmp_dir.base = File{
            .name = "tmp",
            .file_type = .directory,
            .size = 0,
            .data = null,
            .parent = root,
        };
        tmp_dir.entry_count = 0;
        try root.add_entry(&tmp_dir.base);
    }

    // Create /hello.txt file
    if (mm.allocate_advanced(@sizeOf(File))) |file_mem| {
        const hello_file = @as(*File, @ptrCast(@alignCast(file_mem.ptr)));
        const content = "Hello from ZigKern VFS!\nThis is a simple file system.\n";

        if (mm.allocate_advanced(content.len)) |data_mem| {
            for (0..content.len) |i| {
                data_mem[i] = content[i];
            }

            hello_file.* = File{
                .name = "hello.txt",
                .file_type = .regular,
                .size = content.len,
                .data = data_mem,
                .parent = root,
            };

            try root.add_entry(hello_file);
        }
    }
}

pub fn open(path: []const u8, mode: FileMode) ?u32 {
    const file = resolve_path(path) orelse return null;

    // Find free file descriptor slot
    for (0..MAX_OPEN_FILES) |i| {
        if (open_files[i] == null) {
            open_files[i] = FileDescriptor{
                .id = next_fd_id,
                .file = file,
                .position = 0,
                .mode = mode,
            };
            next_fd_id += 1;
            return open_files[i].?.id;
        }
    }

    return null; // No free file descriptors
}

pub fn close(fd: u32) bool {
    for (0..MAX_OPEN_FILES) |i| {
        if (open_files[i]) |*file_desc| {
            if (file_desc.id == fd) {
                open_files[i] = null;
                return true;
            }
        }
    }
    return false;
}

pub fn read(fd: u32, buffer: []u8) usize {
    for (0..MAX_OPEN_FILES) |i| {
        if (open_files[i]) |*file_desc| {
            if (file_desc.id == fd and file_desc.mode.read) {
                const bytes_read = file_desc.file.read(buffer, file_desc.position);
                file_desc.position += bytes_read;
                return bytes_read;
            }
        }
    }
    return 0;
}

pub fn write(fd: u32, data: []const u8) usize {
    for (0..MAX_OPEN_FILES) |i| {
        if (open_files[i]) |*file_desc| {
            if (file_desc.id == fd and file_desc.mode.write) {
                const bytes_written = file_desc.file.write(data, file_desc.position) catch 0;
                file_desc.position += bytes_written;
                return bytes_written;
            }
        }
    }
    return 0;
}

fn resolve_path(path: []const u8) ?*File {
    if (root_directory == null) return null;

    const root = root_directory.?;

    // Handle root path
    if (str_equal(path, "/")) {
        return &root.base;
    }

    // Simple path resolution (only handles /filename for now)
    if (path.len > 1 and path[0] == '/') {
        const filename = path[1..];
        return root.find_entry(filename);
    }

    return null;
}

fn str_equal(a: []const u8, b: []const u8) bool {
    if (a.len != b.len) return false;
    for (0..a.len) |i| {
        if (a[i] != b[i]) return false;
    }
    return true;
}

pub fn list_directory(path: []const u8) ?[]const *File {
    const file = resolve_path(path) orelse return null;

    if (file.file_type != .directory) return null;

    const dir = @as(*Directory, @ptrCast(@alignCast(file)));
    return dir.list_entries();
}

pub fn get_vfs_stats() VFSStats {
    var total_files: usize = 0;
    var total_directories: usize = 0;
    var open_fd_count: usize = 0;

    // Count open file descriptors
    for (open_files) |fd| {
        if (fd != null) open_fd_count += 1;
    }

    // Count files in root directory
    if (root_directory) |root| {
        count_files_recursive(&root.base, &total_files, &total_directories);
    }

    return VFSStats{
        .total_files = total_files,
        .total_directories = total_directories,
        .open_file_descriptors = open_fd_count,
    };
}

fn count_files_recursive(file: *const File, files: *usize, dirs: *usize) void {
    if (file.file_type == .directory) {
        dirs.* += 1;
        const dir = @as(*const Directory, @ptrCast(@alignCast(file)));
        for (0..dir.entry_count) |i| {
            count_files_recursive(dir.entries[i], files, dirs);
        }
    } else {
        files.* += 1;
    }
}

pub const VFSStats = struct {
    total_files: usize,
    total_directories: usize,
    open_file_descriptors: usize,
};