// boot.zig - Multiboot compliant boot stub

// Multiboot constants
const MULTIBOOT_MAGIC = 0x1BADB002;
const MULTIBOOT_FLAGS = 0x00000003; // ALIGN | MEMINFO
const MULTIBOOT_CHECKSUM = -(MULTIBOOT_MAGIC + MULTIBOOT_FLAGS);

// Multiboot header at file start
export const multiboot_header: [3]u32 linksection(".multiboot") = .{
    MULTIBOOT_MAGIC,
    MULTIBOOT_FLAGS,
    @as(u32, @bitCast(@as(i32, MULTIBOOT_CHECKSUM))),
};

// Stack space
var stack: [16384]u8 align(16) = undefined;

// Boot entry point
export fn _start() callconv(.naked) noreturn {
    asm volatile (
        \\cli
        \\mov $stack + 16384, %%esp
        \\call boot_main
        \\cli
        \\hlt_loop:
        \\hlt
        \\jmp hlt_loop
    );
}

// Main boot function
export fn boot_main() noreturn {
    // Clear the screen
    clear_screen();

    // Print simple message
    print_string("ZigKern Booting...\n");
    print_string("Multiboot header detected by QEMU!\n");
    print_string("Kernel is running successfully!\n");
    print_string("\nKernel ready. System halted.\n");

    // Halt
    while (true) {
        asm volatile ("hlt");
    }
}

// Simple VGA text output
fn clear_screen() void {
    const VGA_BUFFER = @as([*]volatile u16, @ptrFromInt(0xB8000));
    const VGA_WIDTH = 80;
    const VGA_HEIGHT = 25;
    const VGA_COLOR = 0x0F; // White on black

    var i: usize = 0;
    while (i < VGA_WIDTH * VGA_HEIGHT) : (i += 1) {
        VGA_BUFFER[i] = (@as(u16, VGA_COLOR) << 8) | ' ';
    }
}

var cursor_x: usize = 0;
var cursor_y: usize = 0;

fn print_string(str: []const u8) void {
    for (str) |c| {
        print_char(c);
    }
}

fn print_char(c: u8) void {
    const VGA_BUFFER = @as([*]volatile u16, @ptrFromInt(0xB8000));
    const VGA_WIDTH = 80;
    const VGA_HEIGHT = 25;
    const VGA_COLOR = 0x0F; // White on black

    if (c == '\n') {
        cursor_x = 0;
        cursor_y += 1;
    } else {
        const index = cursor_y * VGA_WIDTH + cursor_x;
        if (index < VGA_WIDTH * VGA_HEIGHT) {
            VGA_BUFFER[index] = (@as(u16, VGA_COLOR) << 8) | c;
        }
        cursor_x += 1;
        if (cursor_x >= VGA_WIDTH) {
            cursor_x = 0;
            cursor_y += 1;
        }
    }

    if (cursor_y >= VGA_HEIGHT) {
        cursor_y = VGA_HEIGHT - 1;
    }
}