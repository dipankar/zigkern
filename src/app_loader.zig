// Application Loader for ZigKern
// Loads ELF binaries (like Redis) into the unikernel

const std = @import("std");

// ELF constants
const EI_MAG0 = 0;
const EI_MAG1 = 1;
const EI_MAG2 = 2;
const EI_MAG3 = 3;
const EI_CLASS = 4;
const EI_DATA = 5;

const ELFMAG0 = 0x7f;
const ELFMAG1 = 'E';
const ELFMAG2 = 'L';
const ELFMAG3 = 'F';
const ELFCLASS32 = 1;
const ELFDATA2LSB = 1;

const ET_EXEC = 2;
const EM_386 = 3;
const EV_CURRENT = 1;

const PT_LOAD = 1;

// ELF header structure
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

// Program header structure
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

// Application context
const AppContext = struct {
    entry_point: u32,
    stack_base: u32,
    heap_base: u32,
    loaded_size: u32,
};

// Simple memory allocator for app loading (local)
var app_heap_memory: [64 * 1024]u8 align(8) = undefined; // 64KB for app loading
var app_heap_offset: usize = 0;

fn app_alloc(size: usize) ?*anyopaque {
    const aligned_size = (size + 7) & ~@as(usize, 7);
    if (app_heap_offset + aligned_size > app_heap_memory.len) return null;

    const ptr = &app_heap_memory[app_heap_offset];
    app_heap_offset += aligned_size;
    return @ptrCast(ptr);
}

// Validate ELF header
fn validate_elf_header(elf_data: []const u8) !*const ElfHeader {
    if (elf_data.len < @sizeOf(ElfHeader)) {
        return error.InvalidELF;
    }

    const header = @as(*const ElfHeader, @ptrCast(@alignCast(elf_data.ptr)));

    // Check ELF magic
    if (header.e_ident[EI_MAG0] != ELFMAG0 or
        header.e_ident[EI_MAG1] != ELFMAG1 or
        header.e_ident[EI_MAG2] != ELFMAG2 or
        header.e_ident[EI_MAG3] != ELFMAG3) {
        return error.InvalidELFMagic;
    }

    // Check 32-bit, little-endian, x86
    if (header.e_ident[EI_CLASS] != ELFCLASS32 or
        header.e_ident[EI_DATA] != ELFDATA2LSB or
        header.e_machine != EM_386) {
        return error.UnsupportedELF;
    }

    // Check executable
    if (header.e_type != ET_EXEC) {
        return error.NotExecutable;
    }

    return header;
}

// Load program segments using kernel heap allocation
fn load_program_segments(elf_data: []const u8, header: *const ElfHeader) !u32 {
    var segments_loaded: u32 = 0;

    // Get program headers
    const ph_offset = header.e_phoff;
    const ph_count = header.e_phnum;
    const ph_size = header.e_phentsize;

    var i: u16 = 0;
    while (i < ph_count) : (i += 1) {
        const ph_addr = ph_offset + i * ph_size;
        if (ph_addr + @sizeOf(ProgramHeader) > elf_data.len) {
            return error.InvalidProgramHeader;
        }

        const ph_data = elf_data[ph_addr..ph_addr + @sizeOf(ProgramHeader)];
        const ph = @as(*const ProgramHeader, @ptrCast(@alignCast(ph_data.ptr)));

        if (ph.p_type == PT_LOAD) {
            // Validate segment data
            if (ph.p_offset + ph.p_filesz > elf_data.len) {
                return error.InvalidProgramHeader;
            }

            // Allocate memory from kernel heap for this segment
            const segment_size = ph.p_memsz;
            if (app_alloc(segment_size)) |allocated_mem| {
                const segment_data = elf_data[ph.p_offset..ph.p_offset + ph.p_filesz];
                const dest = @as([*]u8, @ptrCast(allocated_mem));

                // Copy segment data to allocated memory
                @memcpy(dest[0..segment_data.len], segment_data);

                // Zero BSS if needed
                if (ph.p_memsz > ph.p_filesz) {
                    const bss_start = dest + ph.p_filesz;
                    const bss_size = ph.p_memsz - ph.p_filesz;
                    @memset(bss_start[0..bss_size], 0);
                }

                segments_loaded += 1;
            } else {
                return error.OutOfMemory;
            }
        }
    }

    return segments_loaded;
}

// Main application loader function
pub fn load_application(elf_data: []const u8) !AppContext {
    // Validate ELF header
    const header = try validate_elf_header(elf_data);

    // Load program segments
    const segments = try load_program_segments(elf_data, header);

    if (segments == 0) {
        return error.NoLoadableSegments;
    }

    // Set up application context
    const context = AppContext{
        .entry_point = header.e_entry,
        .stack_base = 0x7fff0000, // Standard stack location
        .heap_base = 0x08000000,  // Heap starts after program
        .loaded_size = @intCast(elf_data.len),
    };

    return context;
}

// Execute loaded application
pub fn execute_application(context: AppContext) noreturn {
    // Set up stack
    asm volatile (
        \\mov %[stack], %%esp
        \\push $0
        \\push $0
        \\jmp *%[entry]
        :
        : [stack] "r" (context.stack_base),
          [entry] "r" (context.entry_point),
    );

    // Should never reach here
    while (true) {
        asm volatile ("hlt");
    }
}

// Test function to simulate loading
pub fn test_application_loader() void {
    // This would be called with actual Redis binary data
    // For now, just demonstrate the interface

    // Mock ELF data (normally read from Redis binary)
    _ = [_]u8{
        0x7f, 'E', 'L', 'F', // ELF magic
        1,    // 32-bit
        1,    // little-endian
        1,    // EV_CURRENT
        0, 0, 0, 0, 0, 0, 0, 0, 0, // padding
        2, 0, // ET_EXEC
        3, 0, // EM_386
        // ... rest would be actual ELF data
    } ++ [_]u8{0} ** 100; // Pad to minimum size

    // This is just a demonstration - real implementation would:
    // 1. Read Redis binary from storage
    // 2. Parse and load it properly
    // 3. Set up proper execution environment
}