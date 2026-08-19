// gdt.zig - Global Descriptor Table setup for x86_64

const console = @import("../../console.zig");

// GDT Entry structure
const GDTEntry = packed struct {
    limit_low: u16,
    base_low: u16,
    base_middle: u8,
    access: u8,
    granularity: u8,
    base_high: u8,
};

// GDT Pointer structure
const GDTPointer = packed struct {
    limit: u16,
    base: u64,
};

// GDT with 5 entries (null, kernel code, kernel data, user code, user data)
var gdt_entries: [5]GDTEntry = undefined;
var gdt_ptr: GDTPointer = undefined;

// Access byte flags
const PRESENT: u8 = 1 << 7;
const DPL_0: u8 = 0 << 5;
const DPL_3: u8 = 3 << 5;
const DESCRIPTOR_TYPE: u8 = 1 << 4;
const EXECUTABLE: u8 = 1 << 3;
const DIRECTION_CONFORMING: u8 = 1 << 2;
const READABLE_WRITABLE: u8 = 1 << 1;
const ACCESSED: u8 = 1 << 0;

// Granularity byte flags
const GRANULARITY_4K: u8 = 1 << 7;
const SIZE_32: u8 = 1 << 6;
const LONG_MODE: u8 = 1 << 5;

pub fn init_gdt() void {
    console.print("    Setting up GDT... ");

    // Null descriptor
    set_gdt_gate(0, 0, 0, 0, 0);

    // Kernel code segment (64-bit)
    set_gdt_gate(1, 0, 0xFFFFFFFF, PRESENT | DPL_0 | DESCRIPTOR_TYPE | EXECUTABLE | READABLE_WRITABLE, GRANULARITY_4K | LONG_MODE);

    // Kernel data segment
    set_gdt_gate(2, 0, 0xFFFFFFFF, PRESENT | DPL_0 | DESCRIPTOR_TYPE | READABLE_WRITABLE, GRANULARITY_4K | SIZE_32);

    // User code segment (64-bit)
    set_gdt_gate(3, 0, 0xFFFFFFFF, PRESENT | DPL_3 | DESCRIPTOR_TYPE | EXECUTABLE | READABLE_WRITABLE, GRANULARITY_4K | LONG_MODE);

    // User data segment
    set_gdt_gate(4, 0, 0xFFFFFFFF, PRESENT | DPL_3 | DESCRIPTOR_TYPE | READABLE_WRITABLE, GRANULARITY_4K | SIZE_32);

    // Set up GDT pointer
    gdt_ptr.limit = @sizeOf(@TypeOf(gdt_entries)) - 1;
    gdt_ptr.base = @intFromPtr(&gdt_entries);

    // Load GDT
    load_gdt();

    console.println("OK");
}

fn set_gdt_gate(num: usize, base: u32, limit: u32, access: u8, gran: u8) void {
    gdt_entries[num].base_low = @truncate(base & 0xFFFF);
    gdt_entries[num].base_middle = @truncate((base >> 16) & 0xFF);
    gdt_entries[num].base_high = @truncate((base >> 24) & 0xFF);

    gdt_entries[num].limit_low = @truncate(limit & 0xFFFF);
    gdt_entries[num].granularity = @truncate((limit >> 16) & 0x0F);

    gdt_entries[num].granularity |= gran & 0xF0;
    gdt_entries[num].access = access;
}

fn load_gdt() void {
    // Simplified GDT loading for now
    // asm volatile ("lgdt %[ptr]" : : [ptr] "m" (gdt_ptr));
}
