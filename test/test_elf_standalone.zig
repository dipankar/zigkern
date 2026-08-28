// Self-contained ELF loader test
const std = @import("std");

// Embedded ELF structures and loader code
const ElfHeader = extern struct {
    e_ident: [16]u8,
    e_type: u16,
    e_machine: u16,
    e_version: u32,
    e_entry: u32,
    e_phoff: u32,
    e_shoff: u32,
    e_flags: u32,
    e_ehsize: u16,
    e_phentsize: u16,
    e_phnum: u16,
    e_shentsize: u16,
    e_shnum: u16,
    e_shstrndx: u16,
};

const ProgramHeader = extern struct {
    p_type: u32,
    p_offset: u32,
    p_vaddr: u32,
    p_paddr: u32,
    p_filesz: u32,
    p_memsz: u32,
    p_flags: u32,
    p_align: u32,
};

const AppContext = struct {
    entry_point: u64,
    stack_base: u64,
    heap_base: u64,
    loaded_size: usize,
};

const ELF_MAGIC: [4]u8 = [4]u8{ 0x7F, 'E', 'L', 'F' };
const ELF_CLASS_32: u8 = 1;
const ET_EXEC: u16 = 2;
const EM_386: u16 = 3;
const PT_LOAD: u32 = 1;

fn validate_elf_header(header: *const ElfHeader) bool {
    // Check ELF magic
    if (!std.mem.eql(u8, header.e_ident[0..4], &ELF_MAGIC)) {
        return false;
    }

    // Check 32-bit
    if (header.e_ident[4] != ELF_CLASS_32) {
        return false;
    }

    // Check executable
    if (header.e_type != ET_EXEC) {
        return false;
    }

    // Check x86
    if (header.e_machine != EM_386) {
        return false;
    }

    return true;
}

fn load_application(binary_data: []const u8) !AppContext {
    if (binary_data.len < @sizeOf(ElfHeader)) {
        return error.InvalidELF;
    }

    const elf_header = @as(*const ElfHeader, @ptrCast(@alignCast(binary_data.ptr)));

    if (!validate_elf_header(elf_header)) {
        return error.InvalidELFHeader;
    }

    // Simple success case
    return AppContext{
        .entry_point = elf_header.e_entry,
        .stack_base = 0x80000000,
        .heap_base = 0x90000000,
        .loaded_size = binary_data.len,
    };
}

pub fn main() !void {
    std.debug.print("=== ELF Loader Test Harness ===\n", .{});

    // Read our mini redis binary
    const file = std.fs.cwd().openFile("tiny_redis_32", .{}) catch |err| {
        std.debug.print("Failed to open tiny_redis_32: {}\n", .{err});
        return;
    };
    defer file.close();

    // Get file size
    const file_size = try file.getEndPos();
    std.debug.print("Binary size: {} bytes\n", .{file_size});

    // Read file content
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    const content = try file.readToEndAlloc(allocator, file_size);
    defer allocator.free(content);

    std.debug.print("File read successfully\n", .{});

    // Test ELF parsing
    if (load_application(content)) |context| {
        std.debug.print("✓ ELF parsing successful!\n", .{});
        std.debug.print("Entry point: 0x{X}\n", .{context.entry_point});
        std.debug.print("Stack: 0x{X}\n", .{context.stack_base});
        std.debug.print("Heap: 0x{X}\n", .{context.heap_base});
        std.debug.print("Size: {} bytes\n", .{context.loaded_size});
    } else |err| {
        std.debug.print("ELF parsing failed: {}\n", .{err});
    }
}