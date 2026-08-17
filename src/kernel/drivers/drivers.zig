// drivers.zig - Device driver framework

// Minimal helpers; avoid std in freestanding kernel
fn eql(a: []const u8, b: []const u8) bool {
    if (a.len != b.len) return false;
    var i: usize = 0;
    while (i < a.len) : (i += 1) if (a[i] != b[i]) return false;
    return true;
}

// Device types
pub const DeviceType = enum {
    block,
    character,
    network,
    graphics,
    input,
};

// Base device structure
pub const Device = struct {
    id: u32,
    name: []const u8,
    device_type: DeviceType,
    initialized: bool,

    // Virtual functions for device operations
    init_fn: *const fn (*Device) void,
    read_fn: *const fn (*Device, []u8) usize,
    write_fn: *const fn (*Device, []const u8) usize,
    cleanup_fn: *const fn (*Device) void,

    // Initialize the device
    pub fn init(self: *Device) void {
        self.init_fn(self);
        self.initialized = true;
        // std.debug.print("Device {}: Initialized {}\n", .{%self.id, self.name});
    }

    // Read from the device
    pub fn read(self: *Device, buffer: []u8) usize {
        if (!self.initialized) {
            // std.debug.print("Device {}: Not initialized\n", .{%self.id});
            return 0;
        }
        return self.read_fn(self, buffer);
    }

    // Write to the device
    pub fn write(self: *Device, data: []const u8) usize {
        if (!self.initialized) {
            // std.debug.print("Device {}: Not initialized\n", .{%self.id});
            return 0;
        }
        return self.write_fn(self, data);
    }

    // Clean up the device
    pub fn cleanup(self: *Device) void {
        if (self.initialized) {
            self.cleanup_fn(self);
            self.initialized = false;
            // std.debug.print("Device {}: Cleaned up\n", .{%self.id});
        }
    }
};

// Driver manager (static capacity)
pub const MAX_DEVICES: usize = 16;
pub const DriverManager = struct {
    devices: [MAX_DEVICES]Device,
    count: usize,
    next_id: u32,

    pub fn init() DriverManager {
        return DriverManager{
            .devices = undefined,
            .count = 0,
            .next_id = 1,
        };
    }

    pub fn register_device(self: *DriverManager, device: Device) !void {
        if (self.count >= MAX_DEVICES) return error.OutOfSpace;
        var new_device = device;
        new_device.id = self.next_id;
        self.devices[self.count] = new_device;
        self.count += 1;
        self.next_id += 1;
    }

    pub fn find_device(self: *DriverManager, name: []const u8) ?*Device {
        var i: usize = 0;
        while (i < self.count) : (i += 1) {
            if (eql(self.devices[i].name, name)) {
                return &self.devices[i];
            }
        }
        return null;
    }

    pub fn init_all_devices(self: *DriverManager) void {
        var i: usize = 0;
        while (i < self.count) : (i += 1) {
            self.devices[i].init();
        }
    }

    pub fn cleanup_all_devices(self: *DriverManager) void {
        var i: usize = 0;
        while (i < self.count) : (i += 1) {
            self.devices[i].cleanup();
        }
    }
};

// Serial I/O temporarily disabled to avoid inline asm issues on Zig 0.15

// Console device implementation
const ConsoleDevice = struct {
    base: Device,

    const vga_cols: usize = 80;
    const vga_rows: usize = 25;
    const vga_mem: *volatile [vga_cols * vga_rows]u16 = @ptrFromInt(0xb8000);
    const serial_port: u16 = 0x3f8; // COM1 (unused stub)
    var cursor_col: usize = 0;
    var cursor_row: usize = 0;
    const attr: u16 = 0x07; // light grey on black

    // Initialize serial port (stub)
    fn init_serial() void {}

    // Write a character to serial port (stub)
    fn serial_write_char(ch: u8) void { _ = ch; }

    // Console-specific initialization
    fn init_console(device: *Device) void {
        _ = device;
        // Initialize serial port
        init_serial();
        // Console initialization code would go here
        // std.debug.print("ConsoleDevice: Console initialized\n", .{});
    }

    // Console read function
    fn read_console(device: *Device, buffer: []u8) usize {
        _ = device;
        _ = buffer;
        // Console read implementation would go here
        // std.debug.print("ConsoleDevice: Read operation\n", .{});
        return 0;
    }

    // Console write function
    fn write_console(device: *Device, data: []const u8) usize {
        _ = device;
        var written: usize = 0;
        var i: usize = 0;
        while (i < data.len) : (i += 1) {
            const ch: u8 = data[i];
            // Serial output disabled in this configuration
            if (ch == '\n') {
                serial_write_char('\r'); // Carriage return for serial
                cursor_col = 0;
                if (cursor_row + 1 >= vga_rows) {
                    scroll();
                } else {
                    cursor_row += 1;
                }
            } else if (ch == '\r') {
                cursor_col = 0;
            } else {
                put_char(ch);
            }
            written += 1;
        }
        return written;
    }

    // Console cleanup function
    fn cleanup_console(device: *Device) void {
        _ = device;
        // Console cleanup code would go here
        // std.debug.print("ConsoleDevice: Console cleaned up\n", .{});
    }

    fn put_char(ch: u8) void {
        const index: usize = cursor_row * vga_cols + cursor_col;
        vga_mem.*[index] = (@as(u16, ch) | (attr << 8));
        cursor_col += 1;
        if (cursor_col >= vga_cols) {
            cursor_col = 0;
            if (cursor_row + 1 >= vga_rows) {
                scroll();
            } else {
                cursor_row += 1;
            }
        }
    }

    fn scroll() void {
        // Move each row up by one
        var r: usize = 1;
        while (r < vga_rows) : (r += 1) {
            var c: usize = 0;
            while (c < vga_cols) : (c += 1) {
                const from_idx = r * vga_cols + c;
                const to_idx = (r - 1) * vga_cols + c;
                vga_mem.*[to_idx] = vga_mem.*[from_idx];
            }
        }
        // Clear last row
        var c2: usize = 0;
        while (c2 < vga_cols) : (c2 += 1) {
            vga_mem.*[(vga_rows - 1) * vga_cols + c2] = (@as(u16, ' ') | (attr << 8));
        }
        if (cursor_row > 0) cursor_row -= 1;
        cursor_col = 0;
    }
};

// Serial COM1 device implementation

// Create a console device
pub fn create_console_device() Device {
    return Device{
        .id = 0,
        .name = "console",
        .device_type = DeviceType.character,
        .initialized = false,
        .init_fn = ConsoleDevice.init_console,
        .read_fn = ConsoleDevice.read_console,
        .write_fn = ConsoleDevice.write_console,
        .cleanup_fn = ConsoleDevice.cleanup_console,
    };
}

// Serial device omitted in this configuration to avoid inline asm constraints on Zig 0.15

// Global driver manager instance
var g_driver_manager: ?DriverManager = null;

// Initialize the global driver manager
pub fn init_driver_manager() void {
    g_driver_manager = DriverManager.init();
    // std.debug.print("DriverManager: Initialized\n", .{});
}

// Register a device
pub fn register_device(device: Device) !void {
    if (g_driver_manager) |*manager| {
        try manager.register_device(device);
    } else {
        return error.DriverManagerNotInitialized;
    }
}

// Initialize all devices
pub fn init_all_devices() void {
    if (g_driver_manager) |*manager| {
        manager.init_all_devices();
    }
}

// Clean up all devices
pub fn cleanup_all_devices() void {
    if (g_driver_manager) |*manager| {
        manager.cleanup_all_devices();
    }
}

// Find a registered device by name (global helper)
pub fn find_device(name: []const u8) ?*Device {
    if (g_driver_manager) |*manager| {
        return manager.find_device(name);
    }
    return null;
}
