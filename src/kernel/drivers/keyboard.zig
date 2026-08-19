// keyboard.zig - PS/2 Keyboard driver

const console = @import("../console.zig");

// Keyboard scancode to ASCII mapping (US layout, simplified)
const scancode_to_ascii = [_]u8{
    0,   27,  '1', '2', '3', '4', '5', '6', '7', '8', '9', '0', '-', '=', 8,
    9, 'q', 'w', 'e', 'r', 't', 'y', 'u', 'i', 'o', 'p', '[', ']', 10,
    0,   'a', 's', 'd', 'f', 'g', 'h', 'j', 'k', 'l', ';', '\'', '`',
    0,   '\\', 'z', 'x', 'c', 'v', 'b', 'n', 'm', ',', '.', '/', 0,
    '*', 0, ' ', 0,
};

// Keyboard state
var shift_pressed = false;
var ctrl_pressed = false;
var alt_pressed = false;

// Input buffer (simple circular buffer)
const BUFFER_SIZE = 256;
var input_buffer: [BUFFER_SIZE]u8 = undefined;
var buffer_read_pos: usize = 0;
var buffer_write_pos: usize = 0;
var buffer_count: usize = 0;

// Special scancodes
const SCANCODE_LSHIFT = 0x2A;
const SCANCODE_RSHIFT = 0x36;
const SCANCODE_LCTRL = 0x1D;
const SCANCODE_LALT = 0x38;

pub fn init_keyboard() void {
    console.print("    Initializing keyboard driver... ");

    // Clear input buffer
    buffer_read_pos = 0;
    buffer_write_pos = 0;
    buffer_count = 0;

    // Reset keyboard state
    shift_pressed = false;
    ctrl_pressed = false;
    alt_pressed = false;

    console.println("OK");
}

pub fn handle_scancode(scancode: u8) void {
    const key_released = (scancode & 0x80) != 0;
    const key_code = scancode & 0x7F;

    if (key_released) {
        // Handle key releases
        switch (key_code) {
            SCANCODE_LSHIFT, SCANCODE_RSHIFT => shift_pressed = false,
            SCANCODE_LCTRL => ctrl_pressed = false,
            SCANCODE_LALT => alt_pressed = false,
            else => {},
        }
    } else {
        // Handle key presses
        switch (key_code) {
            SCANCODE_LSHIFT, SCANCODE_RSHIFT => shift_pressed = true,
            SCANCODE_LCTRL => ctrl_pressed = true,
            SCANCODE_LALT => alt_pressed = true,
            else => {
                // Convert scancode to ASCII and add to buffer
                if (key_code < scancode_to_ascii.len) {
                    var ascii = scancode_to_ascii[key_code];

                    if (ascii != 0) {
                        // Apply shift modifier for letters
                        if (shift_pressed and ascii >= 'a' and ascii <= 'z') {
                            ascii = ascii - 'a' + 'A';
                        }

                        // Handle special key combinations
                        if (ctrl_pressed and ascii == 'c') {
                            console.println("^C");
                            return;
                        }

                        // Add to buffer if there's space
                        if (buffer_count < BUFFER_SIZE) {
                            input_buffer[buffer_write_pos] = ascii;
                            buffer_write_pos = (buffer_write_pos + 1) % BUFFER_SIZE;
                            buffer_count += 1;

                            // Echo character to console (except special chars)
                            if (ascii >= ' ' and ascii <= '~') {
                                console.putchar(ascii);
                            } else if (ascii == '\n') {
                                console.putchar('\n');
                            } else if (ascii == 8) {
                                console.putchar(8); console.putchar(' '); console.putchar(8); // Backspace with erase
                            }
                        }
                    }
                }
            },
        }
    }
}

// Read a character from input buffer (non-blocking)
pub fn read_char() ?u8 {
    if (buffer_count == 0) return null;

    const ch = input_buffer[buffer_read_pos];
    buffer_read_pos = (buffer_read_pos + 1) % BUFFER_SIZE;
    buffer_count -= 1;

    return ch;
}

// Read a line from input buffer (blocks until newline)
pub fn read_line(buffer: []u8) usize {
    var pos: usize = 0;

    while (pos < buffer.len - 1) {
        if (read_char()) |ch| {
            if (ch == '\n') {
                buffer[pos] = 0; // Null terminate
                return pos;
            } else if (ch == 8 and pos > 0) {
                pos -= 1;
            } else if (ch >= ' ') {
                buffer[pos] = ch;
                pos += 1;
            }
        } else {
            // No character available, yield to other threads
            const sched = @import("../sched/sched.zig");
            sched.yield();
        }
    }

    buffer[pos] = 0;
    return pos;
}

// Get keyboard statistics
pub fn get_keyboard_stats() KeyboardStats {
    return KeyboardStats{
        .buffer_count = buffer_count,
        .shift_pressed = shift_pressed,
        .ctrl_pressed = ctrl_pressed,
        .alt_pressed = alt_pressed,
    };
}

pub const KeyboardStats = struct {
    buffer_count: usize,
    shift_pressed: bool,
    ctrl_pressed: bool,
    alt_pressed: bool,
};