// console.zig - Direct console output for kernel

// VGA text mode constants
const VGA_WIDTH = 80;
const VGA_HEIGHT = 25;
const VGA_MEMORY = @as([*]volatile u16, @ptrFromInt(0xB8000));

// Console state
var cursor_x: usize = 0;
var cursor_y: usize = 0;
const VGA_COLOR = 0x0F; // White text on black background

// Clear the screen
pub fn clear() void {
    var i: usize = 0;
    while (i < VGA_WIDTH * VGA_HEIGHT) : (i += 1) {
        VGA_MEMORY[i] = (@as(u16, VGA_COLOR) << 8) | ' ';
    }
    cursor_x = 0;
    cursor_y = 0;
}

// Put a character at current cursor position
pub fn putchar(c: u8) void {
    if (c == '\n') {
        cursor_x = 0;
        cursor_y += 1;
    } else if (c == '\r') {
        cursor_x = 0;
    } else {
        const index = cursor_y * VGA_WIDTH + cursor_x;
        if (index < VGA_WIDTH * VGA_HEIGHT) {
            VGA_MEMORY[index] = (@as(u16, VGA_COLOR) << 8) | c;
        }
        cursor_x += 1;
    }

    // Handle line wrapping
    if (cursor_x >= VGA_WIDTH) {
        cursor_x = 0;
        cursor_y += 1;
    }

    // Handle scrolling
    if (cursor_y >= VGA_HEIGHT) {
        scroll();
        cursor_y = VGA_HEIGHT - 1;
    }
}

// Scroll the screen up by one line
fn scroll() void {
    // Move all lines up
    var y: usize = 1;
    while (y < VGA_HEIGHT) : (y += 1) {
        var x: usize = 0;
        while (x < VGA_WIDTH) : (x += 1) {
            const from = y * VGA_WIDTH + x;
            const to = (y - 1) * VGA_WIDTH + x;
            VGA_MEMORY[to] = VGA_MEMORY[from];
        }
    }

    // Clear the last line
    const last_line_start = (VGA_HEIGHT - 1) * VGA_WIDTH;
    var x: usize = 0;
    while (x < VGA_WIDTH) : (x += 1) {
        VGA_MEMORY[last_line_start + x] = (@as(u16, VGA_COLOR) << 8) | ' ';
    }
}

// Print a string
pub fn print(str: []const u8) void {
    for (str) |c| {
        putchar(c);
    }
}

// Print a string with newline
pub fn println(str: []const u8) void {
    print(str);
    putchar('\n');
}

// Print a number as decimal
pub fn print_number(num: u64) void {
    if (num == 0) {
        putchar('0');
        return;
    }

    var n = num;
    var digits: [20]u8 = undefined;
    var count: usize = 0;

    while (n > 0) {
        digits[count] = @as(u8, @intCast(n % 10)) + '0';
        n /= 10;
        count += 1;
    }

    // Print digits in reverse order
    while (count > 0) {
        count -= 1;
        putchar(digits[count]);
    }
}

// Print a number as hexadecimal
pub fn print_hex(num: u64) void {
    print("0x");
    if (num == 0) {
        putchar('0');
        return;
    }

    var n = num;
    var digits: [16]u8 = undefined;
    var count: usize = 0;

    while (n > 0) {
        const digit = @as(u8, @intCast(n % 16));
        if (digit < 10) {
            digits[count] = digit + '0';
        } else {
            digits[count] = digit - 10 + 'A';
        }
        n /= 16;
        count += 1;
    }

    // Print digits in reverse order
    while (count > 0) {
        count -= 1;
        putchar(digits[count]);
    }
}

// Simple formatted print function
pub fn printf(comptime fmt: []const u8, args: anytype) void {
    comptime var i = 0;
    inline while (i < fmt.len) : (i += 1) {
        if (fmt[i] == '{' and i + 1 < fmt.len and fmt[i + 1] == '}') {
            // Handle argument
            if (args.len > 0) {
                const arg = args[0];
                const T = @TypeOf(arg);
                switch (@typeInfo(T)) {
                    .Int => print_number(arg),
                    .Pointer => |ptr_info| {
                        if (ptr_info.child == u8) {
                            print(arg);
                        }
                    },
                    else => print("<unknown>"),
                }
                args = args[1..];
            }
            i += 1; // Skip the '}'
        } else {
            putchar(fmt[i]);
        }
    }
}